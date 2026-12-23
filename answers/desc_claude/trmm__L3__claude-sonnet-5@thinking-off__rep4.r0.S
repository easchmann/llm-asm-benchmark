/* call-id: 019241 */
.text
.globl trmm
.type trmm,@function

# void trmm(long m, long n, double alpha, const double *A, double *B)
# rdi = m, rsi = n, xmm0 = alpha, rdx = A, rcx = B

trmm:
    testq   %rdi, %rdi
    jle     .Ldone
    testq   %rsi, %rsi
    jle     .Ldone

    # Save m, n in callee-saved-ish temp registers (we use registers not needing save beyond what we push)
    # Plan registers:
    # r8  = m
    # r9  = n
    # r10 = A
    # r11 = B
    # rbx = i (row index), saved/restored
    # r12 = row stride of A in bytes = m*8
    # r13 = row stride of B in bytes = n*8
    # r14 = pointer to B row i (accumulator row), scratch
    # r15 = k loop variable
    # xmm0 = alpha broadcast later into ymm/xmm as needed

    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    push    %rbp

    movq    %rdi, %r8        # m
    movq    %rsi, %r9        # n
    movq    %rdx, %r10       # A
    movq    %rcx, %r11       # B

    leaq    0(,%r8,8), %r12  # A row stride in bytes = m*8
    leaq    0(,%r9,8), %r13  # B row stride in bytes = n*8

    # broadcast alpha into ymm1 (4 doubles) and keep xmm1 for scalar/tail use
    vmovsd  %xmm0, %xmm1, %xmm1   # keep alpha in xmm1 low
    vbroadcastsd %xmm0, %ymm2     # ymm2 = alpha broadcast

    xorq    %rbx, %rbx       # i = 0

.Lrow_loop:
    cmpq    %r8, %rbx
    jge     .Lrows_done

    # row_i_ptr = B + i*n  (in elements) -> use byte stride
    movq    %rbx, %rax
    imulq   %r13, %rax       # rax = i * (n*8 bytes)... wait r13 already bytes, need i * r13
    # Actually r13 = n*8 (stride in bytes for one row). i*r13 gives byte offset for row i.
    addq    %r11, %rax
    movq    %rax, %r14       # r14 = &B[i][0]  (this will be our accumulator row pointer, we add into it)

    # We need a temporary buffer to accumulate sum, because we add k>i rows into row i's values
    # but row i is also part of the sum (k=i term is just B[i][:] itself, coefficient 1).
    # So start accumulation in-place: B[i][:] already holds its own value, we just add A[k][i]*B[k][:] for k>i.
    # Then scale whole row i by alpha at the end.

    movq    %rbx, %r15
    incq    %r15              # k = i+1

.Lk_loop:
    cmpq    %r8, %r15
    jge     .Lk_done

    # A[k][i] : address = A + k*A_row_stride + i*8
    movq    %r15, %rax
    imulq   %r12, %rax        # rax = k * (m*8)
    addq    %r10, %rax
    leaq    (%rax, %rbx, 8), %rax   # + i*8
    vmovsd  (%rax), %xmm3      # xmm3 = A[k][i]
    # broadcast to ymm3
    vbroadcastsd %xmm3, %ymm3

    # row k pointer: B + k * (n*8 bytes)
    movq    %r15, %rax
    imulq   %r13, %rax
    addq    %r11, %rax
    movq    %rax, %rbp        # rbp = &B[k][0]

    xorq    %rcx, %rcx        # j = 0 (byte offset counter in elements), reuse rcx carefully (B ptr was in r11 now)
    # process n columns, 4 doubles at a time with AVX2, remainder scalar

    movq    %r9, %rdx         # n
    xorq    %rax, %rax        # j = 0

.Lcol_loop4:
    movq    %rax, %rcx
    addq    $4, %rcx
    cmpq    %rdx, %rcx
    jg      .Lcol_tail

    vmovupd (%rbp, %rax, 8), %ymm4      # B[k][j..j+3]
    vmulpd  %ymm3, %ymm4, %ymm4         # * A[k][i]
    vmovupd (%r14, %rax, 8), %ymm5      # B[i][j..j+3]
    vaddpd  %ymm4, %ymm5, %ymm5
    vmovupd %ymm5, (%r14, %rax, 8)

    addq    $4, %rax
    jmp     .Lcol_loop4

.Lcol_tail:
    cmpq    %rdx, %rax
    jge     .Lcol_done

    vmovsd  (%rbp, %rax, 8), %xmm4
    vmulsd  %xmm3, %xmm4, %xmm4
    vmovsd  (%r14, %rax, 8), %xmm5
    vaddsd  %xmm4, %xmm5, %xmm5
    vmovsd  %xmm5, (%r14, %rax, 8)

    incq    %rax
    jmp     .Lcol_tail

.Lcol_done:
    incq    %r15
    jmp     .Lk_loop

.Lk_done:
    # scale row i by alpha: B[i][j] *= alpha for j in [0,n)
    movq    %r9, %rdx
    xorq    %rax, %rax

.Lscale_loop4:
    movq    %rax, %rcx
    addq    $4, %rcx
    cmpq    %rdx, %rcx
    jg      .Lscale_tail

    vmovupd (%r14, %rax, 8), %ymm4
    vmulpd  %ymm2, %ymm4, %ymm4
    vmovupd %ymm4, (%r14, %rax, 8)

    addq    $4, %rax
    jmp     .Lscale_loop4

.Lscale_tail:
    cmpq    %rdx, %rax
    jge     .Lscale_done

    vmovsd  (%r14, %rax, 8), %xmm4
    vmulsd  %xmm1, %xmm4, %xmm4
    vmovsd  %xmm4, (%r14, %rax, 8)

    incq    %rax
    jmp     .Lscale_tail

.Lscale_done:
    incq    %rbx
    jmp     .Lrow_loop

.Lrows_done:
    vzeroupper
    pop     %rbp
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    ret

.Ldone:
    ret

.size trmm, .-trmm
