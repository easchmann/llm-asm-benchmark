

```asm
    .globl gemver
    .type gemver, @function

gemver:
    # System V AMD64 ABI:
    # Integer args: rdi, rsi, rdx, rcx, r8, r9, then stack
    # Float args:   xmm0, xmm1, ...
    #
    # void gemver(long n, double alpha, double beta,
    #             double *A, const double *u1, const double *v1,
    #             const double *u2, const double *v2,
    #             double *w, double *x, const double *y, const double *z)
    #
    # rdi = n, rsi = A, rdx = u1, rcx = v1, r8 = u2, r9 = v2
    # [rsp+0]=w, [rsp+8]=x, [rsp+16]=y, [rsp+24]=z
    # xmm0 = alpha, xmm1 = beta

    # Load stack arguments
    mov     0(%rsp),  %r10
    mov     8(%rsp),  %r11
    mov     16(%rsp), %r12
    mov     24(%rsp), %r13

    # Save alpha and beta to callee-saved XMM registers
    movsd   %xmm0, %xmm14
    movsd   %xmm1, %xmm15

    # Prologue
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    push    %r16
    push    %r17
    sub     $8, %rsp          # 16 + 56 + 8 = 80, 80 % 16 = 0

    # Register map:
    # %rbx = n, %rax = n*8 (row stride)
    # %rsi = A, %rdx = u1, %rcx = v1, %r8 = u2, %r9 = v2
    # %r10 = w, %r11 = x, %r12 = y, %r13 = z
    # %xmm14 = alpha, %xmm15 = beta

    mov     %rdi, %rbx
    test    %rbx, %rbx
    jz      .done

    lea     0(,%rbx,8), %rax  # row stride = n * 8 bytes

    # ============================================================
    # Step 1: A[i][j] += u1[i]*v1[j] + u2[i]*v2[j]
    # ============================================================
    mov     %rsi, %r14        # A row pointer
    mov     %rdx, %r15        # u1 pointer
    mov     %r8,  %r16        # u2 pointer
    mov     %rbx, %r17        # i remaining

.step1_i:
    vbroadcastsd (%r15), %ymm2   # ymm2 = [u1[i]] x 4
    vbroadcastsd (%r16), %ymm3   # ymm3 = [u2[i]] x 4

    mov     %rcx, %r18        # v1 ptr
    mov     %r9,  %r19        # v2 ptr
    mov     %r14, %r20        # A row ptr
    mov     %rbx, %r21        # j remaining

    mov     %r21, %r22
    shr     $2, %r22          # n/4 full groups
    and     $3, %r21          # remainder

.step1_j4:
    test    %r22, %r22
    jz      .step1_tail
    dec     %r22

    vmovupd (%r18), %ymm4
    vmulpd  %ymm2, %ymm4     # u1[i] * v1[j..j+3]

    vmovupd (%r19), %ymm5
    vmulpd  %ymm3, %ymm5     # u2[i] * v2[j..j+3]

    vaddpd  %ymm4, %ymm5     # sum

    vmovupd (%r20), %ymm6
    vaddpd  %ymm5, %ymm6     # A[i][j..j+3] += sum
    vmovupd %ymm6, (%r20)

    add     $32, %r18
    add     $32, %r19
    add     $32, %r20
    jmp     .step1_j4

.step1_tail:
    test    %r21, %r21
    jz      .step1_next_i

.step1_tail_loop:
    dec     %r21
    movsd   (%r18), %xmm4
    mulsd   %xmm2, %xmm4
    movsd   (%r19), %xmm5
    mulsd   %xmm3, %xmm5
    addsd   %xmm4, %xmm5
    movsd   (%r20), %xmm6
    addsd   %xmm5, %xmm6
    movsd   %xmm6, (%r20)
    add     $8, %r18
    add     $8, %r19
    add     $8, %r20
    test    %r21, %r21
    jnz     .step1_tail_loop

.step1_next_i:
    add     %rax, %r14
    add     $8,  %r15
    add     $8,  %r16
    dec     %r17
    test    %r17, %r17
    jnz     .step1_i

    # ============================================================
    # Step 2: x[i] += beta * sum_j A[j][i] * y[j]
    # Rewritten: for each row j, x[k] += (beta * y[j]) * A[j][k]
    # ============================================================
    vbroadcastsd %xmm15, %ymm3   # ymm3 = [beta] x 4

    mov     %rsi, %r14        # A pointer (row j)
    mov     %r12, %r15        # y pointer
    mov     %r11, %r16        # x pointer
    mov     %rbx, %r17        # j remaining

.step2_j:
    vbroadcastsd (%r15), %ymm2   # ymm2 = [y[j]] x 4
    vmulpd  %ymm3, %ymm2         # ymm2 = [beta * y[j]] x 4

    mov     %rbx, %r18        # k remaining

    mov     %r18, %r19
    shr     $2, %r19          # n/4
    and     $3, %r18          # remainder

.step2_k4:
    test    %r19, %r19
    jz      .step2_tail
    dec     %r19

    vmovupd (%r14), %ymm4     # A[j][k..k+3]
    vmul
