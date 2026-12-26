.globl gemm
.text

gemm:
    # Save callee-saved rbx
    pushq %rbx

    # Preserve alpha and beta in xmm8 and xmm9 (callee-saved in SysV is xmm6–xmm15)
    vmovapd %xmm0, %xmm8       # alpha
    vmovapd %xmm1, %xmm9       # beta

    # Broadcast beta to ymm5
    vbroadcastsd %xmm9, %ymm5

    # Compute nj & -4 as vector loop bound
    movq %rsi, %rbx
    andq $-4, %rbx             # rbx = nj & ~3

    # Outer loop over rows i
    xorl %edi, %edi            # i = 0
.Lrow_loop:
    cmpq %rdi, %rdi            # placeholder (loop condition below)
    # Use rdi as row counter; store actual row index in r12 (also callee-saved)
    # But we'll use a separate counter in r12
    pushq %r12
    xorl %r12d, %r12d
.Lrow_loop_start:
    cmpq %r12, %rdi            # compare row count with rdi? -- we'll keep rdi = ni, r12 = i
    # Actually, adjust: rdi = ni at entry, we'll use r12 as i, and rdi as remaining counter
    # Let's re-purpose: rdi = ni, r12 = i, and use r13 as temporary
    # But we already used rdi as caller arg; we'll store ni in r13 (callee-saved)
    pushq %r13
    movq %rdi, %r13            # r13 = ni
    # Reset i
    xorl %r12d, %r12d

.Lrow_loop_begin:
    cmpq %r12, %r13            # i < ni
    jge .Lrow_done

    # Scale C row by beta
    # C row points to rcx (current C row)
    # Vector part: j = 0 to rbx-1 step 4
    xorl %eax, %eax            # j = 0
    cmpq %rbx, %rax
    jge .Lscale_scalar

.Lscale_vec:
    # Load C[i][j..j+3]
    vmovupd (%rcx,%rax,8), %ymm3
    vmulpd %ymm5, %ymm3, %ymm3
    vmovupd %ymm3, (%rcx,%rax,8)
    addq $4, %rax
    cmpq %rbx, %rax
    jl .Lscale_vec

.Lscale_scalar:
    # Scalar tail
    cmpq %rsi, %rax
    jge .Ldone_scale
.Lscale_scalar_loop:
    movsd (%rcx,%rax,8), %xmm3
    mulsd %xmm9, %xmm3
    movsd %xmm3, (%rcx,%rax,8)
    incq %rax
    cmpq %rsi, %rax
    jl .Lscale_scalar_loop

.Ldone_scale:
    # Now k loop: for k = 0 to nk-1
    xorl %r11d, %r11d          # k = 0
    # r10 will point to row k of B; initialize r10 = B (but B is in r9)
    movq %r9, %r10

.Lk_loop:
    cmpq %rdx, %r11            # k < nk?
    jge .Lk_done

    # Compute s = alpha * A[i][k]
    # A row in r8, offset 8*k
    movsd (%r8,%r11,8), %xmm0
    mulsd %xmm8, %xmm0         # s = alpha * A[i][k]
    vbroadcastsd %xmm0, %ymm2  # ymm2 = [s,s,s,s]

    # Vector part: j = 0 to rbx-1 step 4
    xorl %eax, %eax
    cmpq %rbx, %rax
    jge .Lk_scalar

.Lk_vec:
    vmovupd (%r10,%rax,8), %ymm3   # B[k][j..j+3]
    vmovupd (%rcx,%rax,8), %ymm4   # C[i][j..j+3]
    vmulpd %ymm2, %ymm3, %ymm3     # s * B
    vaddpd %ymm3, %ymm4, %ymm3     # C + s*B
    vmovupd %ymm3, (%rcx,%rax,8)
    addq $4, %rax
    cmpq %rbx, %rax
    jl .Lk_vec

.Lk_scalar:
    cmpq %rsi, %rax
    jge .Lk_advance
.Lk_scalar_loop:
    movsd (%r10,%rax,8), %xmm3     # B[k][j]
    movsd (%rcx,%rax,8), %xmm4     # C[i][j]
    mulsd %xmm0, %xmm3             # s * B (note: xmm0 still contains s)
    addsd %xmm3, %xmm4
    movsd %xmm4, (%rcx,%rax,8)
    incq %rax
    cmpq %rsi, %rax
    jl .Lk_scalar_loop

.Lk_advance:
    # r10 += 8*nj
    leaq (%r10,%rsi,8), %r10
    incq %r11
    jmp .Lk_loop

.Lk_done:
    # Advance C row by 8*nj, A row by 8*nk
    addq %rsi, %rcx
    addq %rdx, %r8
    # Increment row counter
    incq %r12
    jmp .Lrow_loop_begin

.Lrow_done:
    popq %r13
    popq %r12
    vzeroupper
    popq %rbx
    ret
