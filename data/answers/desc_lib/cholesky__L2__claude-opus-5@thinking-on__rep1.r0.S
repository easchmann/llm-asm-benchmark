/* cholesky: A = L*L^T, row-major, in-place.  call-id: 533036 */

    .text

/* ---- horizontal sum of ymm\a into xmm\a, using xmm\t as scratch ---- */
.macro HSUM a, t
    vextractf128  $1, %ymm\a, %xmm\t
    vaddpd        %xmm\t, %xmm\a, %xmm\a
    vunpckhpd     %xmm\a, %xmm\a, %xmm\t
    vaddsd        %xmm\t, %xmm\a, %xmm\a
.endm

/* ---- DOT1: xmm0 = sum_{k<count} p[k]*q[k]
         in: %r14 = p, %r12 = q, %rbx = count (all clobbered) ---- */
.macro DOT1
    vxorpd  %ymm0, %ymm0, %ymm0
    cmp     $4, %rbx
    jb      2f
1:
    vmovupd (%r12), %ymm2
    vmovupd (%r14), %ymm1
    vmulpd  %ymm2, %ymm1, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    add     $32, %r12
    add     $32, %r14
    sub     $4, %rbx
    cmp     $4, %rbx
    jae     1b
2:
    HSUM 0, 1
    test    %rbx, %rbx
    jz      4f
3:
    vmovsd  (%r14), %xmm1
    vmulsd  (%r12), %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    add     $8, %r14
    add     $8, %r12
    dec     %rbx
    jnz     3b
4:
.endm

/* ---- DOT4: xmm0/xmm3/xmm4/xmm5 = dots of four rows against q
         in: %r14,%r15,%rbp,%rdi = p0..p3, %r12 = q, %rbx = count ---- */
.macro DOT4
    vxorpd  %ymm0, %ymm0, %ymm0
    vxorpd  %ymm3, %ymm3, %ymm3
    vxorpd  %ymm4, %ymm4, %ymm4
    vxorpd  %ymm5, %ymm5, %ymm5
    cmp     $4, %rbx
    jb      2f
1:
    vmovupd (%r12), %ymm2
    vmovupd (%r14), %ymm1
    vmulpd  %ymm2, %ymm1, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    vmovupd (%r15), %ymm6
    vmulpd  %ymm2, %ymm6, %ymm6
    vaddpd  %ymm6, %ymm3, %ymm3
    vmovupd (%rbp), %ymm7
    vmulpd  %ymm2, %ymm7, %ymm7
    vaddpd  %ymm7, %ymm4, %ymm4
    vmovupd (%rdi), %ymm1
    vmulpd  %ymm2, %ymm1, %ymm1
    vaddpd  %ymm1, %ymm5, %ymm5
    add     $32, %r12
    add     $32, %r14
    add     $32, %r15
    add     $32, %rbp
    add     $32, %rdi
    sub     $4, %rbx
    cmp     $4, %rbx
    jae     1b
2:
    HSUM 0, 1
    HSUM 3, 1
    HSUM 4, 1
    HSUM 5, 1
    test    %rbx, %rbx
    jz      4f
3:
    vmovsd  (%r12), %xmm2
    vmovsd  (%r14), %xmm1
    vmulsd  %xmm2, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    vmovsd  (%r15), %xmm6
    vmulsd  %xmm2, %xmm6, %xmm6
    vaddsd  %xmm6, %xmm3, %xmm3
    vmovsd  (%rbp), %xmm7
    vmulsd  %xmm2, %xmm7, %xmm7
    vaddsd  %xmm7, %xmm4, %xmm4
    vmovsd  (%rdi), %xmm1
    vmulsd  %xmm2, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm5, %xmm5
    add     $8, %r12
    add     $8, %r14
    add     $8, %r15
    add     $8, %rbp
    add     $8, %rdi
    dec     %rbx
    jnz     3b
4:
.endm

    .globl cholesky
    .type   cholesky, @function
cholesky:
    push    %rbx
    push    %rbp
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    mov     %rdi, %rcx              /* n                      */
    mov     %rsi, %r10              /* rowj = A (row 0)       */
    lea     0(,%rcx,8), %r13        /* stride = n*8 bytes     */
    xor     %r8, %r8                /* j = 0                  */
    test    %rcx, %rcx
    jle     .Lsucc

.Ljloop:
/* ---------------- diagonal element (i == j) ---------------- */
    mov     %r8,  %rbx              /* count = j              */
    mov     %r10, %r14              /* p = rowj               */
    mov     %r10, %r12              /* q = rowj               */
    DOT1
    lea     (%r10,%r8,8), %rax      /* &A[j][j]               */
    vmovsd  (%rax), %xmm1
    vsubsd  %xmm0, %xmm1, %xmm1     /* s = A[j][j] - sum      */
    vxorpd  %xmm2, %xmm2, %xmm2
    vucomisd %xmm2, %xmm1           /* s <= 0 or NaN -> fail  */
    jbe     .Lfail
    vsqrtsd %xmm1, %xmm1, %xmm15    /* d = sqrt(s)            */
    vmovsd  %xmm15, (%rax)

/* ---------------- rows i = j+1 .. n-1 ---------------- */
    mov     %rcx, %r9
    sub     %r8,  %r9
    dec     %r9                     /* rem = n-1-j            */
    lea     (%r10,%r13), %r11       /* rowi base = row j+1    */
    cmp     $4, %r9
    jb      .Ltail

.Lblk4:
    mov     %r8,  %rbx
    mov     %r10, %r12              /* q  = rowj              */
    mov     %r11, %r14              /* p0 = row i             */
    lea     (%r11,%r13), %r15       /* p1 = row i+1           */
    lea     (%r11,%r13,2), %rbp     /* p2 = row i+2           */
    lea     (%r15,%r13,2), %rdi     /* p3 = row i+3           */
    DOT4

    lea     (%r11,%r8,8), %rax      /* &A[i][j]               */
    vmovsd  (%rax), %xmm1
    vsubsd  %xmm0, %xmm1, %xmm1
    vdivsd  %xmm15, %xmm1, %xmm1
    vmovsd  %xmm1, (%rax)
    add     %r13, %rax
    vmovsd  (%rax), %xmm1
    vsubsd  %xmm3, %xmm1, %xmm1
    vdivsd  %xmm15, %xmm1, %xmm1
    vmovsd  %xmm1, (%rax)
    add     %r13, %rax
    vmovsd  (%rax), %xmm1
    vsubsd  %xmm4, %xmm1, %xmm1
    vdivsd  %xmm15, %xmm1, %xmm1
    vmovsd  %xmm1, (%rax)
    add     %r13, %rax
    vmovsd  (%rax), %xmm1
    vsubsd  %xmm5, %xmm1, %xmm1
    vdivsd  %xmm15, %xmm1, %xmm1
    vmovsd  %xmm1, (%rax)

    lea     (%r11,%r13,4), %r11     /* advance 4 rows         */
    sub     $4, %r9
    cmp     $4, %r9
    jae     .Lblk4

.Ltail:
    test    %r9, %r9
    jz      .Lnextj
.Ltail1:
    mov     %r8,  %rbx
    mov     %r10, %r12
    mov     %r11, %r14
    DOT1
    lea     (%r11,%r8,8), %rax
    vmovsd  (%rax), %xmm1
    vsubsd  %xmm0, %xmm1, %xmm1
    vdivsd  %xmm15, %xmm1, %xmm1
    vmovsd  %xmm1, (%rax)
    add     %r13, %r11
    dec     %r9
    jnz     .Ltail1

.Lnextj:
    add     %r13, %r10              /* rowj += stride         */
    inc     %r8
    cmp     %r8, %rcx
    jne     .Ljloop

.Lsucc:
    xor     %eax, %eax
    jmp     .Ldone
.Lfail:
    lea     1(%r8), %rax            /* return j+1             */
.Ldone:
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
