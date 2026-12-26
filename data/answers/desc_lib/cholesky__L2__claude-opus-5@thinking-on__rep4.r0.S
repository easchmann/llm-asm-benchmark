/* call-id: 699207 */
/* Cholesky factorization: A = L*L^T, in-place, lower triangle.
 * long cholesky(long n, double *A)
 *   rdi = n, rsi = A
 * Returns 0 on success, k+1 if leading (k+1)x(k+1) block is not pos. def.
 */

    .text
    .globl cholesky
    .type  cholesky, @function
cholesky:
    push    %rbx
    push    %rbp
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    mov     %rdi, %r8               /* n */
    test    %r8, %r8
    jle     .Lret0

    mov     %r8, %r10
    shl     $3, %r10                /* stride in bytes = n*8 */
    mov     %rsi, %rbx              /* rbx = &A[j*n] (row j), j = 0 */
    xor     %r11, %r11              /* j = 0 */
    mov     %r8, %r9
    sub     $3, %r9                 /* n-3 : limit for 4-row blocks */

/* ---------------- outer loop over columns j ---------------- */
.Lj_loop:
    cmp     %r8, %r11
    jge     .Lret0

/* ---- diagonal element: s = A[j][j] - sum_{k<j} A[j][k]^2 ---- */
    vxorpd  %xmm0, %xmm0, %xmm0
    vxorpd  %ymm4, %ymm4, %ymm4
    xor     %rax, %rax
    mov     %r11, %rcx
    and     $-4, %rcx
    jz      .Ldhs
.Ldl4:
    vmovupd (%rbx,%rax,8), %ymm2
    vmulpd  %ymm2, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm4, %ymm4
    add     $4, %rax
    cmp     %rcx, %rax
    jb      .Ldl4
.Ldhs:
    vextractf128 $1, %ymm4, %xmm2
    vaddpd  %xmm2, %xmm4, %xmm4
    vunpckhpd %xmm4, %xmm4, %xmm2
    vaddsd  %xmm2, %xmm4, %xmm0
.Ldt:
    cmp     %r11, %rax
    jae     .Ldtd
    vmovsd  (%rbx,%rax,8), %xmm2
    vmulsd  %xmm2, %xmm2, %xmm2
    vaddsd  %xmm2, %xmm0, %xmm0
    inc     %rax
    jmp     .Ldt
.Ldtd:
    vmovsd  (%rbx,%r11,8), %xmm1
    vsubsd  %xmm0, %xmm1, %xmm1     /* s */
    vxorpd  %xmm2, %xmm2, %xmm2
    vucomisd %xmm2, %xmm1
    jbe     .Lfail                  /* s <= 0 or NaN */
    vsqrtsd %xmm1, %xmm1, %xmm1     /* d = sqrt(s) */
    vmovsd  %xmm1, (%rbx,%r11,8)

/* ---- column update: rows i = j+1 .. n-1 ---- */
    lea     (%rbx,%r10), %r12       /* &A[i*n], i = j+1 */
    lea     1(%r11), %r13           /* i */

.Li4_check:
    cmp     %r9, %r13
    jge     .Li1_check

    lea     (%r12,%r10), %r14
    lea     (%r14,%r10), %r15
    lea     (%r15,%r10), %rbp
    vxorpd  %ymm4, %ymm4, %ymm4
    vxorpd  %ymm5, %ymm5, %ymm5
    vxorpd  %ymm6, %ymm6, %ymm6
    vxorpd  %ymm7, %ymm7, %ymm7
    xor     %rax, %rax
    mov     %r11, %rcx
    and     $-4, %rcx
    jz      .Lb4hs
.Lb4l:
    vmovupd (%rbx,%rax,8), %ymm3
    vmulpd  (%r12,%rax,8), %ymm3, %ymm2
    vaddpd  %ymm2, %ymm4, %ymm4
    vmulpd  (%r14,%rax,8), %ymm3, %ymm2
    vaddpd  %ymm2, %ymm5, %ymm5
    vmulpd  (%r15,%rax,8), %ymm3, %ymm2
    vaddpd  %ymm2, %ymm6, %ymm6
    vmulpd  (%rbp,%rax,8), %ymm3, %ymm2
    vaddpd  %ymm2, %ymm7, %ymm7
    add     $4, %rax
    cmp     %rcx, %rax
    jb      .Lb4l
.Lb4hs:
    vhaddpd %ymm5, %ymm4, %ymm4
    vhaddpd %ymm7, %ymm6, %ymm6
    vextractf128 $1, %ymm4, %xmm2
    vaddpd  %xmm2, %xmm4, %xmm4     /* [s0, s1] */
    vextractf128 $1, %ymm6, %xmm2
    vaddpd  %xmm2, %xmm6, %xmm6     /* [s2, s3] */
    vunpckhpd %xmm4, %xmm4, %xmm5
    vunpckhpd %xmm6, %xmm6, %xmm7
.Lb4t:
    cmp     %r11, %rax
    jae     .Lb4td
    vmovsd  (%rbx,%rax,8), %xmm3
    vmovsd  (%r12,%rax,8), %xmm2
    vmulsd  %xmm3, %xmm2, %xmm2
    vaddsd  %xmm2, %xmm4, %xmm4
    vmovsd  (%r14,%rax,8), %xmm2
    vmulsd  %xmm3, %xmm2, %xmm2
    vaddsd  %xmm2, %xmm5, %xmm5
    vmovsd  (%r15,%rax,8), %xmm2
    vmulsd  %xmm3, %xmm2, %xmm2
    vaddsd  %xmm2, %xmm6, %xmm6
    vmovsd  (%rbp,%rax,8), %xmm2
    vmulsd  %xmm3, %xmm2, %xmm2
    vaddsd  %xmm2, %xmm7, %xmm7
    inc     %rax
    jmp     .Lb4t
.Lb4td:
    vmovsd  (%r12,%r11,8), %xmm2
    vsubsd  %xmm4, %xmm2, %xmm2
    vdivsd  %xmm1, %xmm2, %xmm2
    vmovsd  %xmm2, (%r12,%r11,8)
    vmovsd  (%r14,%r11,8), %xmm2
    vsubsd  %xmm5, %xmm2, %xmm2
    vdivsd  %xmm1, %xmm2, %xmm2
    vmovsd  %xmm2, (%r14,%r11,8)
    vmovsd  (%r15,%r11,8), %xmm2
    vsubsd  %xmm6, %xmm2, %xmm2
    vdivsd  %xmm1, %xmm2, %xmm2
    vmovsd  %xmm2, (%r15,%r11,8)
    vmovsd  (%rbp,%r11,8), %xmm2
    vsubsd  %xmm7, %xmm2, %xmm2
    vdivsd  %xmm1, %xmm2, %xmm2
    vmovsd  %xmm2, (%rbp,%r11,8)

    lea     (%rbp,%r10), %r12
    add     $4, %r13
    jmp     .Li4_check

/* ---- remaining single rows ---- */
.Li1_check:
    cmp     %r8, %r13
    jge     .Li_done
    vxorpd  %ymm4, %ymm4, %ymm4
    xor     %rax, %rax
    mov     %r11, %rcx
    and     $-4, %rcx
    jz      .Lb1hs
.Lb1l:
    vmovupd (%rbx,%rax,8), %ymm3
    vmulpd  (%r12,%rax,8), %ymm3, %ymm2
    vaddpd  %ymm2, %ymm4, %ymm4
    add     $4, %rax
    cmp     %rcx, %rax
    jb      .Lb1l
.Lb1hs:
    vextractf128 $1, %ymm4, %xmm2
    vaddpd  %xmm2, %xmm4, %xmm4
    vunpckhpd %xmm4, %xmm4, %xmm2
    vaddsd  %xmm2, %xmm4, %xmm4
.Lb1t:
    cmp     %r11, %rax
    jae     .Lb1td
    vmovsd  (%rbx,%rax,8), %xmm3
    vmovsd  (%r12,%rax,8), %xmm2
    vmulsd  %xmm3, %xmm2, %xmm2
    vaddsd  %xmm2, %xmm4, %xmm4
    inc     %rax
    jmp     .Lb1t
.Lb1td:
    vmovsd  (%r12,%r11,8), %xmm2
    vsubsd  %xmm4, %xmm2, %xmm2
    vdivsd  %xmm1, %xmm2, %xmm2
    vmovsd  %xmm2, (%r12,%r11,8)
    add     %r10, %r12
    inc     %r13
    jmp     .Li1_check

.Li_done:
    add     %r10, %rbx
    inc     %r11
    jmp     .Lj_loop

.Lfail:
    lea     1(%r11), %rax
    vzeroupper
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbp
    pop     %rbx
    ret

.Lret0:
    xor     %eax, %eax
    vzeroupper
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbp
    pop     %rbx
    ret

    .size   cholesky, .-cholesky
    .section .note.GNU-stack,"",@progbits
