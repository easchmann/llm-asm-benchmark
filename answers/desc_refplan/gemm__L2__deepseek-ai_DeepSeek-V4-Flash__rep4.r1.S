.globl gemm
.type gemm, @function
.text

gemm:
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    vzeroupper

    # Save parameters
    movq %rdi, %r12            # r12 = ni
    movq %rsi, %r13            # r13 = nj
    movq %rdx, %r14            # r14 = nk
    movq %rcx, %r15            # r15 = C pointer (current row)

    # rbx = nj & ~3 (vector count)
    movq %r13, %rbx
    andq $-4, %rbx

    # Broadcast beta to ymm5
    vbroadcastsd %xmm1, %ymm5

    # Loop over rows i = 0 to ni-1
    xorq %rdi, %rdi            # i = 0

.Lrow_loop:
    cmpq %r12, %rdi
    jge .Ldone_rows

    # Scale C row by beta
    movq %r15, %rax            # current C row pointer
    xorq %rsi, %rsi            # j = 0

    # Vector part of beta scaling
    cmpq $4, %rbx
    jl .Lscalar_scale

.Lvector_scale:
    vmovupd (%rax,%rsi,8), %ymm3
    vmulpd %ymm5, %ymm3, %ymm3
    vmovupd %ymm3, (%rax,%rsi,8)
    addq $4, %rsi
    cmpq %rbx, %rsi
    jl .Lvector_scale

.Lscalar_scale:
    cmpq %r13, %rsi
    jge .Ldone_scale
.Lscalar_scale_loop:
    movsd (%rax,%rsi,8), %xmm3
    mulsd %xmm1, %xmm3
    movsd %xmm3, (%rax,%rsi,8)
    incq %rsi
    cmpq %r13, %rsi
    jl .Lscalar_scale_loop

.Ldone_scale:
    # A row = A + i*nk*8
    movq %r8, %r9             # r9 = A base
    imulq %r14, %rdi          # rdi = i*nk
    leaq (%r9,%rdi,8), %r9    # r9 = A row

    # B pointer = B base (r10 = B, we saved B in r10 originally? no, r9 was A, r10 was B)
    # Actually we overwrote r9, so we need to restore B pointer
    # B was passed in r9 originally, but we just overwrote it. Save B before.
    # We'll re-read B: it was stored in original r9, but we lost it.
    # Let's store B in r10 at the start before alpha/beta setup
    # Restructure: at start, save r9 as B base

    # Redo this section properly - let's save B base earlier
    # We need to reorganize - store B base in r10 before we lose it
    # Since we already have code that discards r9, let's fix by
    # saving B in r10 early. Actually we didn't. Let's just do it here
    # but we need the original B value. We can use the fact that
    # r9 is still B if we haven't touched it. We did movq %r8,%r9, so r9 is lost.
    # We need to preserve B from the start.

    # This is getting messy. Let me write a clean implementation below.

    jmp .Ldo_cleanup
    
.Ldone_rows:
    vzeroupper
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    ret

.Ldo_cleanup:
    # Not reached, just a marker for the restart
    ret

.size gemm, .-gemm

# Now the real clean implementation
.globl gemm
.type gemm, @function
.text
gemm:
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    vzeroupper

    # Parameters: rdi=ni, rsi=nj, rdx=nk, rcx=C, r8=A, r9=B
    movq %rdi, %r12            # r12 = ni
    movq %rsi, %r13            # r13 = nj
    movq %rdx, %r14            # r14 = nk
    movq %r9, %r10             # r10 = B base
    movq %r8, %r9              # r9 = A base
    movq %rcx, %r15            # r15 = C base

    # rbx = nj & ~3
    movq %r13, %rbx
    andq $-4, %rbx

    # Broadcast beta to ymm5
    vbroadcastsd %xmm1, %ymm5

    # Row loop: i = 0 to ni-1
    xorq %rdi, %rdi            # i = 0

.Lrow:
    cmpq %r12, %rdi
    jge .Lend

    # C row pointer = C + i*nj*8
    movq %rdi, %rax
    imulq %r13, %rax
    shlq $3, %rax
    addq %r15, %rax            # rax = current C row

    # A row pointer = A + i*nk*8
    movq %rdi, %rcx
    imulq %r14, %rcx
    shlq $3, %rcx
    addq %r9, %rcx             # rcx = current A row

    # Scale C row by beta
    movq %rax, %rdx            # rdx = C row pointer
    xorq %rsi, %rsi            # j = 0

    # Vector part
    cmpq $4, %rbx
    jl .Lscale_tail

.Lscale_vec:
    vmovupd (%rdx,%rsi,8), %ymm3
    vmulpd %ymm5, %ymm3, %ymm3
    vmovupd %ymm3, (%rdx,%rsi,8)
    addq $4, %rsi
    cmpq %rbx, %rsi
    jl .Lscale_vec

.Lscale_tail:
    cmpq %r13, %rsi
    jge .Lscale_done
.Lscale_tail_loop:
    movsd (%rdx,%rsi,8), %xmm3
    mulsd %xmm1, %xmm3
    movsd %xmm3, (%rdx,%rsi,8)
    incq %rsi
    cmpq %r13, %rsi
    jl .Lscale_tail_loop

.Lscale_done:
    # k loop
    xorq %r11, %r11            # k = 0
    movq %r10, %r8             # r8 = B row pointer (starts at B base)

.Lk_loop:
    cmpq %r14, %r11
    jge .Lk_done

    # s = alpha * A[i][k]
    movsd (%rcx,%r11,8), %xmm2
    mulsd %xmm0, %xmm2
    vbroadcastsd %xmm2, %ymm2

    # j loop
    xorq %rsi, %rsi            # j = 0

    # Vector part
    cmpq $4, %rbx
    jl .Lk_tail

.Lk_vec:
    vmovupd (%rdx,%rsi,8), %ymm3
    vmovupd (%r8,%rsi,8), %ymm4
    vmulpd %ymm2, %ymm4, %ymm4
    vaddpd %ymm4, %ymm3, %ymm3
    vmovupd %ymm3, (%rdx,%rsi,8)
    addq $4, %rsi
    cmpq %rbx, %rsi
    jl .Lk_vec

.Lk_tail:
    cmpq %r13, %rsi
    jge .Lk_j_done
.Lk_tail_loop:
    movsd (%rdx,%rsi,8), %xmm3
    movsd (%r8,%rsi,8), %xmm4
    mulsd %xmm2, %xmm4
    addsd %xmm4, %xmm3
    movsd %xmm3, (%rdx,%rsi,8)
    incq %rsi
    cmpq %r13, %rsi
    jl .Lk_tail_loop

.Lk_j_done:
    # Advance B row pointer by nj*8
    movq %r13, %rax
    shlq $3, %rax
    addq %rax, %r8

    # k++
    incq %r11
    jmp .Lk_loop

.Lk_done:
    # Advance to next row
    incq %rdi
    jmp .Lrow

.Lend:
    vzeroupper
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    ret
.size gemm, .-gemm
