// syrk.s
// void syrk(long n, long m, double alpha, double beta, double *C, const double *A)

.text
.globl syrk
.type syrk, @function

syrk:
    // Arguments:
    // rdi: n
    // rsi: m
    // xmm0: alpha
    // xmm1: beta
    // rdx: C
    // rcx: A

    push    %rbp
    mov     %rsp, %rbp

    movq    %rdx, %r8           // r8 = C
    movq    %rcx, %r9           // r9 = A

    // Set up arguments for OMP loop
    mov     %rdi, %rax          // rax = n
    mov     %rsi, %rdi          // rdi = m (next arg)
    // rsi = i (loop counter)
    // rdx = C
    // rcx = A
    // r8 = alpha (broadcasted)
    // r9 = beta (broadcasted)
    mov     %r8, %rdx
    mov     %r9, %rcx
    vunpcklpd %xmm0, %xmm0, %xmm0 // broadcast alpha to ymm0
    vbroadcastsd %xmm0, %ymm0
    movq    %xmm0, %r8
    vunpcklpd %xmm1, %xmm1, %xmm1 // broadcast beta to ymm1
    vbroadcastsd %xmm1, %ymm1
    movq    %xmm1, %r9

    // rsi = i
    xor     %rsi, %rsi

.Lrow_loop:
    cmp     %rax, %rsi
    jge     .Lend

    // Base pointer for A[i][0]
    mov     %rsi, %r10
    imul    %rdi, %r10
    lea     (%rcx, %r10, 8), %r10  // r10 = A_row_i

    // Base pointer for C[i][0]
    mov     %rsi, %r11
    imul    %rsi, %r11
    lea     (%rdx, %r11, 8), %r11  // r11 = C_row_i

    // J_loop: j from 0 to i
    xor     %r12, %r12          // r12 = j

.Lcol_loop:
    cmp     %rsi, %r12
    jg      .Lnext_row

    // Base pointer for A[j][0]
    mov     %r12, %r13
    imul    %rdi, %r13
    lea     (%rcx, %r13, 8), %r13  // r13 = A_row_j

    // Dot product with SIMD
    vxorpd  %ymm2, %ymm2, %ymm2    // acc1
    vxorpd  %ymm3, %ymm3, %ymm3    // acc2

    mov     %rdi, %r14              // r14 = k
    and     $-8, %r14               // k = m & ~7
    jz      .Lscalar_cleanup1

    xor     %r15, %r15              // k_offset = 0

.Lk_vec_loop:
    vmovupd (%r10, %r15, 8), %ymm4  // A[i][k]
    vmovupd (%r13, %r15, 8), %ymm5  // A[j][k]
    vmulpd  %ymm4, %ymm5, %ymm6
    vaddpd  %ymm6, %ymm2, %ymm2
    vmovupd 32(%r10, %r15, 8), %ymm4
    vmovupd 32(%r13, %r15, 8), %ymm5
    vmulpd  %ymm4, %ymm5, %ymm6
    vaddpd  %ymm6, %ymm3, %ymm3

    add     $8, %r15
    cmp     %r14, %r15
    jb      .Lk_vec_loop

    vaddpd  %ymm2, %ymm3, %ymm2
    vextractf128 $1, %ymm2, %xmm3
    vaddpd  %xmm2, %xmm3, %xmm2
    vunpckhpd %xmm2, %xmm2, %xmm3
    vaddsd  %xmm2, %xmm3, %xmm2

.Lscalar_cleanup1:
    cmp     %rdi, %r14
    jge     .Lstore_result

.Lk_scalar_loop:
    vmovsd  (%r10, %r14, 8), %xmm4
    vmovsd  (%r13, %r14, 8), %xmm5
    vmulsd  %xmm4, %xmm5, %xmm6
    vaddsd  %xmm6, %xmm2, %xmm2
    inc     %r14
    cmp     %rdi, %r14
    jb      .Lk_scalar_loop

.Lstore_result:
    // C[i][j] <- alpha * dot + beta * C[i][j]
    vmulsd  %xmm2, %xmm0, %xmm2
    vmovsd  (%r11, %r12, 8), %xmm4
    vmulsd  %xmm4, %xmm1, %xmm4
    vaddsd  %xmm2, %xmm4, %xmm2
    vmovsd  %xmm2, (%r11, %r12, 8)

    inc     %r12
    jmp     .Lcol_loop

.Lnext_row:
    inc     %rsi
    jmp     .Lrow_loop

.Lend:
    pop     %rbp
    ret
