    .text
    .globl cholesky
    .type cholesky, @function

/* long cholesky(long n, double *A)
     rdi = n, rsi = A  */

cholesky:
    push    %rbp
    mov     %rsp, %rbp
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    mov     %rdi, %r8               /* n */
    mov     %rsi, %r9               /* A base */
    test    %r8, %r8
    jle     .Lret0

    xor     %r10, %r10              /* j = 0 */
    mov     %r8, %r11
    shl     $3, %r11                /* rowstep = n*8 */

.Louter:
    /* rowj = A + j*n*8 */
    mov     %r10, %rax
    imul    %r11, %rax
    lea     (%r9,%rax), %r12        /* r12 = rowj pointer */

    /* d = rowj[j] - sum_{k<j} rowj[k]^2 */
    vmovsd  (%r12,%r10,8), %xmm0    /* d */
    vxorpd  %xmm1, %xmm1, %xmm1     /* scalar acc */
    vxorpd  %ymm2, %ymm2, %ymm2     /* vector acc */

    xor     %rcx, %rcx              /* k = 0 */
    mov     %r10, %rdx
    and     $-4, %rdx               /* j & ~3 */
    test    %rdx, %rdx
    jle     .Ldiag_tail
.Ldiag_v:
    vmovupd (%r12,%rcx,8), %ymm3
    vfmadd231pd %ymm3, %ymm3, %ymm2
    add     $4, %rcx
    cmp     %rdx, %rcx
    jl      .Ldiag_v
.Ldiag_tail:
    cmp     %r10, %rcx
    jge     .Ldiag_done
.Ldiag_s:
    vmovsd  (%r12,%rcx,8), %xmm3
    vfmadd231sd %xmm3, %xmm3, %xmm1
    add     $1, %rcx
    cmp     %r10, %rcx
    jl      .Ldiag_s
.Ldiag_done:
    /* horizontal sum of ymm2 */
    vextractf128 $1, %ymm2, %xmm4
    vaddpd  %xmm4, %xmm2, %xmm4
    vunpckhpd %xmm4, %xmm4, %xmm5
    vaddsd  %xmm5, %xmm4, %xmm4
    vaddsd  %xmm1, %xmm4, %xmm4
    vsubsd  %xmm4, %xmm0, %xmm0     /* d */

    /* if d is not greater than 0.0, return j+1 */
    vxorpd  %xmm5, %xmm5, %xmm5
    vcomisd %xmm5, %xmm0
    jbe     .Lfail

    vsqrtsd %xmm0, %xmm0, %xmm0     /* d = sqrt(d) */
    vmovsd  %xmm0, (%r12,%r10,8)
    vmovapd %xmm0, %xmm15           /* keep d */

    /* inner loop over i = j+1 .. n-1 */
    lea     1(%r10), %r13           /* i */
    cmp     %r8, %r13
    jge     .Lnext_j

    mov     %r13, %rax
    imul    %r11, %rax
    lea     (%r9,%rax), %r14        /* rowi */

.Lloop_i:
    vmovsd  (%r14,%r10,8), %xmm0    /* s = rowi[j] */
    vxorpd  %xmm1, %xmm1, %xmm1
    vxorpd  %ymm2, %ymm2, %ymm2

    xor     %rcx, %rcx
    mov     %r10, %rdx
    and     $-4, %rdx
    test    %rdx, %rdx
    jle     .Linner_tail
.Linner_v:
    vmovupd (%r14,%rcx,8), %ymm3
    vmovupd (%r12,%rcx,8), %ymm4
    vfmadd231pd %ymm4, %ymm3, %ymm2
    add     $4, %rcx
    cmp     %rdx, %rcx
    jl      .Linner_v
.Linner_tail:
    cmp     %r10, %rcx
    jge     .Linner_done
.Linner_s:
    vmovsd  (%r14,%rcx,8), %xmm3
    vmovsd  (%r12,%rcx,8), %xmm4
    vfmadd231sd %xmm4, %xmm3, %xmm1
    add     $1, %rcx
    cmp     %r10, %rcx
    jl      .Linner_s
.Linner_done:
    vextractf128 $1, %ymm2, %xmm4
    vaddpd  %xmm4, %xmm2, %xmm4
    vunpckhpd %xmm4, %xmm4, %xmm5
    vaddsd  %xmm5, %xmm4, %xmm4
    vaddsd  %xmm1, %xmm4, %xmm4
    vsubsd  %xmm4, %xmm0, %xmm0     /* s */

    vdivsd  %xmm15, %xmm0, %xmm0
    vmovsd  %xmm0, (%r14,%r10,8)

    add     %r11, %r14              /* rowi += n*8 */
    add     $1, %r13
    cmp     %r8, %r13
    jl      .Lloop_i

.Lnext_j:
    add     $1, %r10
    cmp     %r8, %r10
    jl      .Louter

.Lret0:
    xor     %eax, %eax
    vzeroupper
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    pop     %rbp
    ret

.Lfail:
    lea     1(%r10), %rax
    vzeroupper
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    pop     %rbp
    ret

    .size cholesky, .-cholesky
    .section .note.GNU-stack,"",@progbits
