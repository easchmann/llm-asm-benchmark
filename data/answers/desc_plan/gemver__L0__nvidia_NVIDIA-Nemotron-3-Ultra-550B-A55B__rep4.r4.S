/*  void gemver(long n, double alpha, double beta,
 *              double *A, const double *u1, const double *v1,
 *              const double *u2, const double *v2,
 *              double *w, double *x, const double *y, const double *z)
 *
 *  System V AMD64 ABI register mapping on entry:
 *    RDI = n,           XMM0 = alpha
 *    RSI = A,           XMM1 = beta
 *    RDX = u1
 *    RCX = v1
 *    R8  = u2
 *    R9  = v2
 *    [RSP+8]  = w
 *    [RSP+16] = x
 *    [RSP+24] = y
 *    [RSP+32] = z
 */

.section .text
.align 16
.globl gemver
.type gemver, @function

gemver:
    /* ------------------------------------------------------------
     * Prologue: load stack arguments, save callee-saved registers
     * ------------------------------------------------------------ */
    mov     %rdi, %rax                # RAX = n (temporarily in caller-saved)

    /* Load stack arguments w, x before any pushes */
    mov     8(%rsp),  %r10            # w
    mov     16(%rsp), %r11            # x

    /* Save all callee-saved registers we will use */
    push    %rbx                      # save original RBX
    push    %rbp
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    /* Now load y, z from stack (RSP has moved down by 6*8 = 48 bytes) */
    mov     72(%rsp), %r12            # y  (was at 24(%rsp) before pushes)
    mov     80(%rsp), %r13            # z  (was at 32(%rsp) before pushes)

    mov     %rax, %rbx                # RBX = n (now in callee-saved)

    /* Compute stride = n * 8 (bytes per row) */
    mov     %rbx, %rbp
    shl     $3, %rbp                  # RBP = stride

    /* Broadcast alpha and beta to full YMM registers (preserve in YMM6/YMM7) */
    vbroadcastsd  %xmm0, %ymm6        # YMM6 = alpha (4 lanes)
    vbroadcastsd  %xmm1, %ymm7        # YMM7 = beta  (4 lanes)

    /* ------------------------------------------------------------
     * Kernel 1: A += u1*v1^T + u2*v2^T
     *   for i in 0..n-1:
     *       n_vec = n/4, n_rem = n%4
     *       vector loop n_vec times
     *       scalar loop n_rem times
     * ------------------------------------------------------------ */
    mov     %rsi, %r15                # R15 = current row pointer (starts at A)
    xor     %r14, %r14                # R14 = i = 0

.L_k1_outer:
    /* Broadcast u1[i] and u2[i] */
    vmovsd  (%rdx, %r14, 8), %xmm2    # load u1[i]
    vbroadcastsd %xmm2, %ymm2         # YMM2 = u1[i]
    vmovsd  (%r8,  %r14, 8), %xmm3    # load u2[i]
    vbroadcastsd %xmm3, %ymm3         # YMM3 = u2[i]

    /* Vector loop counter = n/4 */
    mov     %rbx, %rdi
    shr     $2, %rdi                  # RDI = n_vec
    xor     %rax, %rax                # byte offset = 0
    test    %rdi, %rdi
    jz      .L_k1_rem                 # skip vector loop if n_vec == 0

.L_k1_vec:
    vmovupd (%rcx, %rax), %ymm4       # load v1[j..j+3]
    vmovupd (%r9,  %rax), %ymm5       # load v2[j..j+3]
    vmulpd  %ymm2, %ymm4, %ymm4       # u1[i] * v1
    vmulpd  %ymm3, %ymm5, %ymm5       # u2[i] * v2
    vaddpd  %ymm4, %ymm5, %ymm4       # combined rank-2 update
    vmovupd (%r15, %rax), %ymm5       # load A[i*n + j..j+3]
    vaddpd  %ymm4, %ymm5, %ymm5       # A += update
    vmovupd %ymm5, (%r15, %rax)       # store
    add     $32, %rax                 # next 4 doubles (32 bytes)
    dec     %rdi
    jnz     .L_k1_vec

    /* Scalar remainder loop */
.L_k1_rem:
    mov     %rbx, %rdi
    and     $3, %rdi                  # RDI = n_rem
    test    %rdi, %rdi
    jz      .L_k1_outer_next

.L_k1_rem_loop:
    vmovsd  (%rcx, %rax), %xmm4       # v1[j]
    vmovsd  (%r9,  %rax), %xmm5       # v2[j]
    vmulsd  %xmm2, %xmm4, %xmm4       # u1[i]*v1[j]
    vmulsd  %xmm3, %xmm5, %xmm5       # u2[i]*v2[j]
    vaddsd  %xmm4, %xmm5, %xmm4
    vmovsd  (%r15, %rax), %xmm5       # A[i*n+j]
    vaddsd  %xmm4, %xmm5, %xmm5
    vmovsd  %xmm5, (%r15, %rax)       # store
    add     $8, %rax
    dec     %rdi
    jnz     .L_k1_rem_loop

.L_k1_outer_next:
    /* Next row */
    add     %rbp, %r15                # R15 += stride
    inc     %r14
    cmp     %rbx, %r14
    jl      .L_k1_outer

    /* ------------------------------------------------------------
     * Kernel 2: x += beta * A^T * y
     *   for j in 0..n-1:
     *       n_vec = n/4, n_rem = n%4
     *       vector loop n_vec times
     *       scalar loop n_rem times
     * ------------------------------------------------------------ */
    mov     %rsi, %r15                # R15 = current row pointer (A + j*stride)
    xor     %r14, %r14                # R14 = j = 0

.L_k2_outer:
    /* Load y[j], compute beta*y[j], broadcast */
    vmovsd  (%r12, %r14, 8), %xmm0    # y[j]
    vmulsd  %xmm7, %xmm0, %xmm0       # beta * y[j]  (XMM7 = beta from YMM7)
    vbroadcastsd %xmm0, %ymm2         # YMM2 = beta*y[j]

    /* Vector loop counter = n/4 */
    mov     %rbx, %rdi
    shr     $2, %rdi                  # RDI = n_vec
    xor     %rax, %rax                # byte offset = 0
    test    %rdi, %rdi
    jz      .L_k2_rem

.L_k2_vec:
    vmovupd (%r15, %rax), %ymm3       # load A[j*n + i..i+3]
    vmulpd  %ymm2, %ymm3, %ymm3       # scale by beta*y[j]
    vmovupd (%r11, %rax), %ymm4       # load x[i..i+3]
    vaddpd  %ymm3, %ymm4, %ymm4       # x += scaled A
    vmovupd %ymm4, (%r11, %rax)       # store
    add     $32, %rax
    dec     %rdi
    jnz     .L_k2_vec

    /* Scalar remainder loop */
.L_k2_rem:
    mov     %rbx, %rdi
    and     $3, %rdi                  # RDI = n_rem
    test    %rdi, %rdi
    jz      .L_k2_outer_next

.L_k2_rem_loop:
    vmovsd  (%r15, %rax), %xmm3       # A[j*n+i]
    vmulsd  %xmm0, %xmm3, %xmm3       # * beta*y[j]
    vmovsd  (%r11, %rax), %xmm4       # x[i]
    vaddsd  %xmm3, %xmm4, %xmm4
    vmovsd  %xmm4, (%r11, %rax)       # store
    add     $8, %rax
    dec     %rdi
    jnz     .L_k2_rem_loop

.L_k2_outer_next:
    add     %rbp, %r15                # next row
    inc     %r14
    cmp     %rbx, %r14
    jl      .L_k2_outer

    /* ------------------------------------------------------------
     * Kernel 3: x += z
     *   Single loop over i = 0..n-1
     *   n_vec = n/4, n_rem = n%4
     * ------------------------------------------------------------ */
    /* Vector loop */
    mov     %rbx, %rdi
    shr     $2, %rdi                  # RDI = n_vec
    xor     %rax, %rax
    test    %rdi, %rdi
    jz      .L_k3_rem

.L_k3_vec:
    vmovupd (%r13, %rax), %ymm2       # load z[i..i+3]
    vmovupd (%r11, %rax), %ymm3       # load x[i..i+3]
    vaddpd  %ymm2, %ymm3, %ymm3
    vmovupd %ymm3, (%r11, %rax)       # store x
    add     $32, %rax
    dec     %rdi
    jnz     .L_k3_vec

    /* Scalar remainder */
.L_k3_rem:
    mov     %rbx, %rdi
    and     $3, %rdi                  # RDI = n_rem
    test    %rdi, %rdi
    jz      .L_k3_done

.L_k3_rem_loop:
    vmovsd  (%r13, %rax), %xmm2
    vmovsd  (%r11, %rax), %xmm3
    vaddsd  %xmm2, %xmm3, %xmm3
    vmovsd  %xmm3, (%r11, %rax)
    add     $8, %rax
    dec     %rdi
    jnz     .L_k3_rem_loop

.L_k3_done:

    /* ------------------------------------------------------------
     * Kernel 4: w += alpha * A * x
     *   for i in 0..n-1:
     *       dot = sum_j A[i*n+j] * x[j]  (vector + remainder)
     *       w[i] += alpha * dot
     * ------------------------------------------------------------ */
    mov     %rsi, %r15                # R15 = current row pointer (A + i*stride)
    xor     %r14, %r14                # R14 = i = 0

.L_k4_outer:
    vxorpd  %ymm2, %ymm2, %ymm2       # YMM2 = vector accumulator (4 partial sums)

    /* Vector loop counter = n/4 */
    mov     %rbx, %rdi
    shr     $2, %rdi                  # RDI = n_vec
    xor     %rax, %rax                # byte offset = 0
    test    %rdi, %rdi
    jz      .L_k4_rem

.L_k4_vec:
    vmovupd (%r15, %rax), %ymm3       # A[i*n + j..j+3]
    vmovupd (%r11, %rax), %ymm4       # x[j..j+3]
    vmulpd  %ymm3, %ymm4, %ymm3
    vaddpd  %ymm3, %ymm2, %ymm2
    add     $32, %rax
    dec     %rdi
    jnz     .L_k4_vec

    /* Scalar remainder loop */
.L_k4_rem:
    vxorpd  %xmm5, %xmm5, %xmm5       # scalar accumulator
    mov     %rbx, %rdi
    and     $3, %rdi                  # RDI = n_rem
    test    %rdi, %rdi
    jz      .L_k4_reduce

.L_k4_rem_loop:
    vmovsd  (%r15, %rax), %xmm3
    vmovsd  (%r11, %rax), %xmm4
    vmulsd  %xmm3, %xmm4, %xmm3
    vaddsd  %xmm3, %xmm5, %xmm5
    add     $8, %rax
    dec     %rdi
    jnz     .L_k4_rem_loop

    /* Horizontal reduction of YMM2 -> XMM3 (low 60 bits = sum) */
.L_k4_reduce:
    vextractf128 $1, %ymm2, %xmm3     # high 128 bits
    vaddpd       %xmm2, %xmm3, %xmm3  # low + high
    vhaddpd      %xmm3, %xmm3, %xmm3  # hadd -> sum in low 64 bits

    /* Add remainder, scale by alpha, update w[i] */
    vaddsd  %xmm5, %xmm3, %xmm3       # total dot product
    vmulsd  %xmm6, %xmm3, %xmm3       # * alpha (XMM6 = alpha from YMM6)
    vmovsd  (%r10, %r14, 8), %xmm4    # load w[i]
    vaddsd  %xmm3, %xmm4, %xmm4
    vmovsd  %xmm4, (%r10, %r14, 8)    # store w[i]

    /* Next row */
    add     %rbp, %r15
    inc     %r14
    cmp     %rbx, %r14
    jl      .L_k4_outer

    /* ------------------------------------------------------------
     * Epilogue: restore callee-saved registers
     * ------------------------------------------------------------ */
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbp
    pop     %rbx
    ret

.size gemver, .-gemver
