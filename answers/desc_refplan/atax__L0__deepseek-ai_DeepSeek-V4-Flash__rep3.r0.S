/* atax: y[j] = 0; tmp[i] = sum_j A[i][j]*x[j]; y[j] += A[i][j]*tmp[i] */
    .text
    .globl atax
    .type atax, @function

atax:
    /* Arguments: m=rsi, n=rdi, A=rdx, x=rcx, y=r8, tmp=r9 */
    /* Use rdi for row counter, rsi for n, r10 for j, r11 for vector end */

    /* Compute r11 = n & -4 (number of columns handled in vector part) */
    movq    %rsi, %r11
    andq    $-4, %r11

    /* 1. Clear y[0..n-1] */
    xorl    %eax, %eax
.Lclear_y_vec:
    cmpq    %r11, %rax
    jge     .Lclear_y_scalar
    vxorpd  %ymm0, %ymm0, %ymm0
    vmovupd %ymm0, (%r8,%rax,8)
    addq    $4, %rax
    jmp     .Lclear_y_vec

.Lclear_y_scalar:
    cmpq    %rsi, %rax
    jge     .Lclear_y_done
    vxorpd  %xmm0, %xmm0, %xmm0
    vmovsd  %xmm0, (%r8,%rax,8)
    incq    %rax
    jmp     .Lclear_y_scalar

.Lclear_y_done:

    /* Prepare row loop: rdx = A, r9 = tmp, rdi = m */
    /* rdi is already m; r9 = tmp pointer */

    /* Outer loop over rows */
.Lrow_loop:
    testq   %rdi, %rdi
    jle     .Ldone

    /* 2a. Dot product tmp[i] = sum_j A[i][j] * x[j] */
    xorl    %eax, %eax          /* j = 0 */
    vxorpd  %ymm0, %ymm0, %ymm0 /* accumulator = 0 */

.Ldot_vec:
    cmpq    %r11, %rax
    jge     .Ldot_vec_done
    vmovupd (%rdx,%rax,8), %ymm1
    vmovupd (%rcx,%rax,8), %ymm2
    vmulpd  %ymm2, %ymm1, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    addq    $4, %rax
    jmp     .Ldot_vec

.Ldot_vec_done:
    /* Reduce 4 lanes to 1 scalar: ymm0 -> xmm0 */
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vunpckhpd %xmm0, %xmm0, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0

.Ldot_scalar:
    cmpq    %rsi, %rax
    jge     .Ldot_done
    vmovsd  (%rdx,%rax,8), %xmm1
    vmovsd  (%rcx,%rax,8), %xmm2
    vmulsd  %xmm2, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    incq    %rax
    jmp     .Ldot_scalar

.Ldot_done:
    /* Store scalar to tmp[i] */
    vmovsd  %xmm0, (%r9)

    /* 2c. Update y[j] += A[i][j] * tmp[i] */
    /* Broadcast tmp[i] to ymm0 */
    vbroadcastsd (%r9), %ymm0
    xorl    %eax, %eax          /* j = 0 */

.Ly_vec:
    cmpq    %r11, %rax
    jge     .Ly_vec_done
    vmovupd (%rdx,%rax,8), %ymm1
    vmulpd  %ymm0, %ymm1, %ymm1
    vmovupd (%r8,%rax,8), %ymm2
    vaddpd  %ymm2, %ymm1, %ymm1
    vmovupd %ymm1, (%r8,%rax,8)
    addq    $4, %rax
    jmp     .Ly_vec

.Ly_vec_done:
.Ly_scalar:
    cmpq    %rsi, %rax
    jge     .Ly_done
    vmovsd  (%rdx,%rax,8), %xmm1
    vmovsd  (%r9), %xmm2
    vmulsd  %xmm2, %xmm1, %xmm1
    vmovsd  (%r8,%rax,8), %xmm3
    vaddsd  %xmm3, %xmm1, %xmm1
    vmovsd  %xmm1, (%r8,%rax,8)
    incq    %rax
    jmp     .Ly_scalar

.Ly_done:
    /* Advance pointers: rdx += 8*n, r9 += 8, decrement rdi */
    leaq    (%rdx,%rsi,8), %rdx
    addq    $8, %r9
    decq    %rdi
    jmp     .Lrow_loop

.Ldone:
    vzeroupper
    ret
    .size atax, .-atax
