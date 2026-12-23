    .globl gemm
    .text
gemm:
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    # Incoming (SysV):
    # rdi = ni, rsi = nj, rdx = nk, xmm0 = alpha, xmm1 = beta,
    # rcx = C, r8 = A, r9 = B

    vbroadcastsd %xmm0, %ymm3       # ymm3 = alpha broadcast
    vbroadcastsd %xmm1, %ymm4       # ymm4 = beta broadcast

    movq    %rsi, %r10
    shlq    $3, %r10                # r10 = nj*8  (row stride in bytes, shared by C and B)

    movq    %rdi, %r14               # r14 = ni counter
    movq    %rcx, %r12               # r12 = row_C (current row of C)
    movq    %r8, %rbx                # rbx = row_A cursor (advances by 8 bytes per k, over all i)

    test    %r14, %r14
    jle     .Ldone

.Louter:
    # ---- C row[i] <- beta * C row[i] ----
    movq    %r12, %rsi
    movq    %r12, %r8
    addq    %r10, %r8                # r8 = end of this C row

.Lscale4:
    movq    %r8, %rax
    subq    %rsi, %rax
    cmpq    $32, %rax
    jl      .Lscale1
    vmovupd (%rsi), %ymm5
    vmulpd  %ymm4, %ymm5, %ymm5
    vmovupd %ymm5, (%rsi)
    addq    $32, %rsi
    jmp     .Lscale4

.Lscale1:
    cmpq    %r8, %rsi
    jge     .Lscaledone
    vmovsd  (%rsi), %xmm5
    vmulsd  %xmm1, %xmm5, %xmm5
    vmovsd  %xmm5, (%rsi)
    addq    $8, %rsi
    jmp     .Lscale1

.Lscaledone:
    movq    %rdx, %rax               # rax = k counter = nk
    movq    %r9, %r15                # r15 = row_B = B (reset to top of B for this i)

    test    %rax, %rax
    jle     .Lkdone

.Lkloop:
    vmovsd  (%rbx), %xmm2            # a_val = A[i][k]
    vmulsd  %xmm0, %xmm2, %xmm2      # t = alpha * a_val
    vbroadcastsd %xmm2, %ymm2        # ymm2 = t,t,t,t

    movq    %r12, %rsi               # C cursor for this row
    movq    %r15, %rcx               # B cursor for this row (row_B)
    movq    %r12, %r8
    addq    %r10, %r8                # r8 = end of C row

.Lj4:
    movq    %r8, %r13
    subq    %rsi, %r13
    cmpq    $32, %r13
    jl      .Lj1
    vmovupd (%rcx), %ymm6
    vmulpd  %ymm2, %ymm6, %ymm6
    vmovupd (%rsi), %ymm7
    vaddpd  %ymm6, %ymm7, %ymm7
    vmovupd %ymm7, (%rsi)
    addq    $32, %rsi
    addq    $32, %rcx
    jmp     .Lj4

.Lj1:
    cmpq    %r8, %rsi
    jge     .Ljdone
    vmovsd  (%rcx), %xmm6
    vmulsd  %xmm2, %xmm6, %xmm6
    vmovsd  (%rsi), %xmm7
    vaddsd  %xmm6, %xmm7, %xmm7
    vmovsd  %xmm7, (%rsi)
    addq    $8, %rsi
    addq    $8, %rcx
    jmp     .Lj1

.Ljdone:
    addq    $8, %rbx                 # advance A cursor to next k
    addq    %r10, %r15               # advance B row pointer to next k
    decq    %rax
    jnz     .Lkloop

.Lkdone:
    addq    %r10, %r12                # advance C to next row
    decq    %r14
    jnz     .Louter

.Ldone:
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    ret
