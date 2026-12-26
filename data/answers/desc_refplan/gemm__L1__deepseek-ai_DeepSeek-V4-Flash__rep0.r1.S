.globl gemm
.text

gemm:
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14

    # Preserve alpha and beta in xmm8/xmm9 (callee-saved in SysV)
    vmovapd %xmm0, %xmm8       # alpha
    vmovapd %xmm1, %xmm9       # beta

    # Broadcast beta to ymm5
    vbroadcastsd %xmm9, %ymm5

    # Byte strides
    shlq $3, %rsi              # rsi = 8*nj (used for C row advance)
    shlq $3, %rdx              # rdx = 8*nk (used for A row advance)

    # Save original nj for scalar loop bound
    movq %rsi, %r14            # r14 = 8*nj
    movq %rsi, %rbx
    shrq $3, %rbx              # rbx = nj (original)
    movq %rbx, %r13            # r13 = nj

    # Vector bound: nj & ~3
    movq %r13, %rbx
    andq $-4, %rbx

    # r12 = row index i
    xorl %r12d, %r12d
    # rdi = ni (unchanged)

.Lrow_loop:
    cmpq %r12, %rdi
    jle .Lrow_done

    # ---- Scale C row by beta ----
    # rcx = C row pointer
    xorl %eax, %eax            # j = 0
    # Vector part: j < rbx, step 4
    cmpq %rbx, %rax
    jge .Lscale_scalar_init

.Lscale_vec:
    vmovupd (%rcx,%rax,8), %ymm3
    vmulpd %ymm5, %ymm3, %ymm3
    vmovupd %ymm3, (%rcx,%rax,8)
    addq $4, %rax
    cmpq %rbx, %rax
    jl .Lscale_vec

.Lscale_scalar_init:
    # scalar tail: j < nj
    cmpq %r13, %rax
    jge .Ldone_scale

.Lscale_scalar:
    movsd (%rcx,%rax,8), %xmm3
    mulsd %xmm9, %xmm3
    movsd %xmm3, (%rcx,%rax,8)
    incq %rax
    cmpq %r13, %rax
    jl .Lscale_scalar

.Ldone_scale:

    # ---- k loop ----
    xorl %r11d, %r11d          # k = 0
    movq %r9, %r10             # r10 = B pointer (row 0)

.Lk_loop:
    cmpq %rdx, %r11            # compare k (bytes) with 8*nk? use separate counter
    # We need to compare k as an index, not byte offset. Use:
    # r11 is index k; rdx is 8*nk. So compare r11*8 with rdx.
    # Simpler: keep nk in rdi? No, rdi=ni.  Use another register.
    # We'll store 8*nk in rdi? But rdi is ni.  Let's store nk in r13? No r13 is nj.
    # Let's recompute: original nk was in rdx before shift; now rdx=8*nk.
    # So we compare r11*8 < rdx.
    leaq (%r11,%r11,7), %rax   # rax = 8*r11 (since lea with scale 8? we use 8*)
    # Actually lea (%r11,%r11,7) = r11*8 (since r11+7*r11=8*r11)
    cmpq %rdx, %rax
    jge .Lk_done

    # Compute s = alpha * A[i][k]
    # r8 = A row pointer
    movsd (%r8,%r11,8), %xmm0
    mulsd %xmm8, %xmm0         # s = alpha*A[i][k]
    vbroadcastsd %xmm0, %ymm2

    # Vector part: j < rbx
    xorl %eax, %eax
    cmpq %rbx, %rax
    jge .Lk_scalar_init

.Lk_vec:
    vmovupd (%r10,%rax,8), %ymm3   # B[k][j..j+3]
    vmovupd (%rcx,%rax,8), %ymm4   # C[i][j..j+3]
    vmulpd %ymm2, %ymm3, %ymm3
    vaddpd %ymm3, %ymm4, %ymm3
    vmovupd %ymm3, (%rcx,%rax,8)
    addq $4, %rax
    cmpq %rbx, %rax
    jl .Lk_vec

.Lk_scalar_init:
    cmpq %r13, %rax
    jge .Lk_advance

.Lk_scalar:
    movsd (%r10,%rax,8), %xmm3
    movsd (%rcx,%rax,8), %xmm4
    mulsd %xmm0, %xmm3         # s*B
    addsd %xmm3, %xmm4
    movsd %xmm4, (%rcx,%rax,8)
    incq %rax
    cmpq %r13, %rax
    jl .Lk_scalar

.Lk_advance:
    addq %r14, %r10            # B pointer += 8*nj
    incq %r11
    jmp .Lk_loop

.Lk_done:
    # Advance C row and A row
    addq %r14, %rcx            # C += 8*nj
    addq %rdx, %r8             # A += 8*nk
    incq %r12
    jmp .Lrow_loop

.Lrow_done:
    vzeroupper
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    ret
