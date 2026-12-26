.globl gemm
.type gemm, @function
.text

gemm:
    pushq %rbx
    vzeroupper

    # Save nj for scalar tail and row advance
    movq %rsi, %r10            # r10 = nj (temporary)
    movq %rsi, %rbx
    andq $-4, %rbx             # rbx = nj & ~3 (vector count)

    # Broadcast beta to ymm5
    vbroadcastsd %xmm1, %ymm5

    # Loop over rows i
    xorq %rdi, %rdi            # i = 0
.Lrow_loop:
    cmpq %rdi, %rsi            # if i >= nj (only to control loop, but actually use rdi)
    # Actually we compare i with ni, but we use rdi as i counter, and needs ni in rdi.
    # Need to preserve ni somewhere; Let's save ni in r11 and use rdi for i.
    # Override: r11 = ni at start.
    # We have the original rdi = ni. Save in r11.
    # Then loop with separate counter.

    # Reload missing: we need to set up i counter. Let's restructure.
    # At entry: rdi=ni, rsi=nj, rdx=nk, rcx=C, r8=A, r9=B
    # We store ni in r11
    movq %rdi, %r11            # r11 = ni
    xorq %rdi, %rdi            # i = 0

.Lrow_start:
    cmpq %r11, %rdi
    jge .Ldone_rows

    # Scale C row by beta
    # C pointer = rcx for current row, copy to r12? use rax for j
    movq %rcx, %r13            # r13 = current C row (new C pointer)
    xorq %rax, %rax            # j = 0

    # Vector part
    cmpq $4, %rbx
    jl .Lscalar_scale

.Lvector_scale:
    vmovupd (%r13,%rax,8), %ymm3
    vmulpd %ymm5, %ymm3, %ymm3
    vmovupd %ymm3, (%r13,%rax,8)
    addq $4, %rax
    cmpq %rbx, %rax
    jl .Lvector_scale

.Lscalar_scale:
    cmpq %rsi, %rax
    jge .Ldone_scale
.Lscalar_scale_loop:
    movsd (%r13,%rax,8), %xmm3
    mulsd %xmm1, %xmm3
    movsd %xmm3, (%r13,%rax,8)
    incq %rax
    cmpq %rsi, %rax
    jl .Lscalar_scale_loop

.Ldone_scale:
    # Now k-loop over nk
    xorq %r11, %r11            # k = 0 (we may reuse; but we need ni later? Save)
    movq %rdx, %r12            # r12 = nk (but we'll use r11? better: keep r12 as nk)
    # We have r12 = nk
    xorq %rcx, %rcx            # k = 0 (use rcx? but rcx holds C pointer; we will use rbx and r13 and others)

    # We preserved: C row pointer in r13, A row pointer? A row = r8 + i*8*nk
    # We need A row base. Compute A_row = r8 + i*8*nk
    movq %r8, %r14            # r14 = A base
    imulq %r12, %rdi          # rdi = i * nk (careful, we overwrote rdi? we must store i in something else)
    # We have j loop used rax but we can still use rax. Actually we're overwriting rdi here. So better use a register to store i.
    # Let's fix: we'll have - i in r15 (callee-saved? but need to push and pop). Use r15 and maybe r14.
    # This is getting messy. I'll align with plan but fix register management.

    # Clean approach:
    # Use rdi as i counter, but we need ni. Save ni in r11 at entry.
    # We already set r11=ni, rdi=0. Loop .Lrow_start uses rdi as i.
    # So compute A_row: r8 + i*8*nk
    # save i in r15 (push r15)
    pushq %r15
    movq %rdi, %r15           # i

    # Compute A_row
    movq %r8, %r14            # r14 = A
    imulq %r12, %r15          # r15 = i*nk
    leaq (%r8,%r15,8), %r14   # r14 = A + i*nk*8

    # C row = r13 already

    # k loop
    xorq %r9, %r9             # k = 0 (r9 used but B pointer is in? we saved B in? B pointer in r9 originally, but we will keep B in r10)
    # We need B row pointer. We'll store B base somewhere, e.g., original r9 was B base.
    movq %r9, %r10            # r10 = B base? Actually revisited: we use r10 as B pointer.
    # But we use r10 later for B row advance? We'll keep.

    # Fix: we have: r8=A, r9=B, rcx=C, rdx=nk, rsi=nj, rdi=i, r11=ni, r12=nk, r13=Crow, r14=Arow
    # r10 will be B pointer.

    movq %r9, %r10            # r10 = B base
    xorq %r9, %r9             # k = 0 (but we'll use r11? cleanup)
    # Actually use rCX for k? rcx holds C pointer but now we can use rcx for k as C pointer is in r13.
    xorq %rcx, %rcx           # k = 0

.Lk_loop:
    cmpq %r12, %rcx
    jge .Ldone_k

    # s = alpha * A[i][k]
    movsd (%r14,%rcx,8), %xmm2
    mulsd %xmm0, %xmm2
    vbroadcastsd %xmm2, %ymm2

    # B row = r10 (points to row k of B)
    xorq %rax, %rax           # j = 0

    # vector part
    cmpq $4, %rbx
    jl .Lscalar_kloop

.Lvector_kloop:
    vmovupd (%r13,%rax,8), %ymm3
    vmovupd (%r10,%rax,8), %ymm4
    vmulpd %ymm2, %ymm4, %ymm4
    vaddpd %ymm4, %ymm3, %ymm3
    vmovupd %ymm3, (%r13,%rax,8)
    addq $4, %rax
    cmpq %rbx, %rax
    jl .Lvector_kloop

.Lscalar_kloop:
    cmpq %rsi, %rax
    jge .Ldone_j

.Lscalar_kloop_loop:
    movsd (%r13,%rax,8), %xmm3
    movsd (%r10,%rax,8), %xmm4
    mulsd %xmm2, %xmm4
    addsd %xmm4, %xmm3
    movsd %xmm3, (%r13,%rax,8)
    incq %rax
    cmpq %rsi, %rax
    jl .Lscalar_kloop_loop

.Ldone_j:
    addq %rsi, %r10           # advance B row by nj*8
    incq %rcx                 # k++
    jmp .Lk_loop

.Ldone_k:
    # Advance C row by nj*8, A row by nk*8
    imulq $8, %rsi, %rax
    addq %rax, %r13
    # A row: r14 += nk*8
    imulq $8, %r12, %rax
    addq %rax, %r14

    incq %rdi                 # i++
    popq %r15
    jmp .Lrow_start

.Ldone_rows:
    vzeroupper
    popq %rbx
    ret
.size gemm, .-gemm
