    .text
    .globl cholesky
    .type cholesky, @function

/*
   long cholesky(long n, double *A)
     rdi = n, rsi = A

   Register usage:
     rdi = n
     rsi = A base
     r8  = j (current column)
     r9  = &A[j*n]  (row j base)
     r10 = i
     r11 = &A[i*n]  (row i base)
     r12 = j & ~3   (vector trip count)
     r14 = n*8      (row stride in bytes)
     rcx = k loop index
*/
cholesky:
    push    %rbp
    mov     %rsp, %rbp
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    xor     %r8, %r8                /* j = 0 */
    lea     0(,%rdi,8), %r14        /* r14 = n*8 */
    mov     %rsi, %r9               /* r9 = &A[0] */

.Lcol_loop:
    cmp     %rdi, %r8
    jge     .Lsuccess

/* d = A[j][j] - sum_{k<j} A[j][k]^2 */
    vxorpd  %xmm0, %xmm0, %xmm0
    vxorpd  %xmm1, %xmm1, %xmm1
    vxorpd  %xmm5, %xmm5, %xmm5
    xor     %rcx, %rcx
    mov     %r8, %r12
    and     $-4, %r12
    test    %r12, %r12
    jz      .Ldiag_tail

.Ldiag_vec:
    vmovupd (%r9,%rcx,8), %ymm2
    vfmadd231pd %ymm2, %ymm2, %ymm1
    add     $4, %rcx
    cmp     %r12, %rcx
    jl      .Ldiag_vec

.Ldiag_tail:
    cmp     %r8, %rcx
    jge     .Ldiag_reduce
.Ldiag_tail_loop:
    vmovsd  (%r9,%rcx,8), %xmm2
    vfmadd231sd %xmm2, %xmm2, %xmm0
    add     $1, %rcx
    cmp     %r8, %rcx
    jl      .Ldiag_tail_loop

.Ldiag_reduce:
    vextractf128 $1, %ymm1, %xmm2
    vaddpd  %xmm2, %xmm1, %xmm1
    vunpckhpd %xmm1, %xmm1, %xmm2
    vaddsd  %xmm2, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0

    vmovsd  (%r9,%r8,8), %xmm3      /* A[j][j] */
    vsubsd  %xmm0, %xmm3, %xmm3     /* d */

/* if (!(d > 0)) return j+1  (jbe also taken when unordered) */
    vxorpd  %xmm4, %xmm4, %xmm4
    vcomisd %xmm4, %xmm3
    jbe     .Lfail

    vsqrtsd %xmm3, %xmm3, %xmm3
    vmovsd  %xmm3, (%r9,%r8,8)
    vmovapd %xmm3, %xmm6            /* pivot kept in xmm6 */

/* for i = j+1 .. n-1 */
    lea     1(%r8), %r10
    cmp     %rdi, %r10
    jge     .Lnext_col

    mov     %r9, %r11
    add     %r14, %r11

.Lrow_loop:
    vxorpd  %xmm0, %xmm0, %xmm0
    vxorpd  %xmm1, %xmm1, %xmm1
    xor     %rcx, %rcx
    test    %r12, %r12
    jz      .Lrow_tail

.Lrow_vec:
    vmovupd (%r11,%rcx,8), %ymm2
    vmovupd (%r9,%rcx,8), %ymm3
    vfmadd231pd %ymm3, %ymm2, %ymm1
    add     $4, %rcx
    cmp     %r12, %rcx
    jl      .Lrow_vec

.Lrow_tail:
    cmp     %r8, %rcx
    jge     .Lrow_reduce
.Lrow_tail_loop:
    vmovsd  (%r11,%rcx,8), %xmm2
    vmovsd  (%r9,%rcx,8), %xmm3
    vfmadd231sd %xmm3, %xmm2, %xmm0
    add     $1, %rcx
    cmp     %r8, %rcx
    jl      .Lrow_tail_loop

.Lrow_reduce:
    vextractf128 $1, %ymm1, %xmm2
    vaddpd  %xmm2, %xmm1, %xmm1
    vunpckhpd %xmm1, %xmm1, %xmm2
    vaddsd  %xmm2, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0

    vmovsd  (%r11,%r8,8), %xmm4
    vsubsd  %xmm0, %xmm4, %xmm4
    vdivsd  %xmm6, %xmm4, %xmm4
    vmovsd  %xmm4, (%r11,%r8,8)

    add     %r14, %r11
    add     $1, %r10
    cmp     %rdi, %r10
    jl      .Lrow_loop

.Lnext_col:
    add     %r14, %r9
    add     $1, %r8
    jmp     .Lcol_loop

.Lsuccess:
    xor     %eax, %eax
    jmp     .Ldone

.Lfail:
    lea     1(%r8), %rax

.Ldone:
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
