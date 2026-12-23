    .text
    .globl cg
    .type cg, @function
    .align 16

/* local variable slots on stack (relative to %rsp) */
    .set N,   0            /* n = nx*ny*nz            */
    .set B,   8            /* b pointer               */
    .set X,  16            /* x pointer               */
    .set IT, 24            /* iters                   */
    .set RR, 32            /* rr (double)             */
    .set W,  40            /* r  = work               */
    .set P,  48            /* p  = work + n           */
    .set Q,  56            /* q  = work + 2n          */
    .set CNT,64            /* iteration counter       */

cg:
    push %rbp
    mov  %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    sub  $72, %rsp

/* args: rdi=nx rsi=ny rdx=nz rcx=iters r8=b r9=x, stack arg work at 16(%rbp) */
    mov  %rdi, %r12            /* nx          */
    mov  %rsi, %r13            /* ny          */
    mov  %rdx, %r14            /* nz          */
    mov  %rsi, %rax
    imul %rdx, %rax            /* ny*nz       */
    mov  %rax, %r15            /* stride_i (elements) */
    imul %rdi, %rax            /* n           */
    mov  %rax, N(%rsp)
    mov  %r8,  B(%rsp)
    mov  %r9,  X(%rsp)
    mov  %rcx, IT(%rsp)

    mov  16(%rbp), %rdx        /* work        */
    mov  N(%rsp), %rax
    shl  $3, %rax              /* 8n bytes    */
    lea  (%rdx,%rax), %rcx     /* p = work+n  */
    mov  %rcx, P(%rsp)
    lea  (%rdx,%rax,2), %rcx   /* q = work+2n */
    mov  %rcx, Q(%rsp)
    mov  %rdx, W(%rsp)         /* r = work    */

/* q = apply(x) */
    mov  X(%rsp), %rdi
    mov  Q(%rsp), %rsi
    call Lapply

/* r = b - q ; p = r */
    mov  W(%rsp), %r8
    mov  P(%rsp), %r9
    mov  Q(%rsp), %r10
    mov  B(%rsp), %r11
    mov  N(%rsp), %rcx
    xor  %eax, %eax
.Linit:
    movsd (%r11), %xmm0
    subsd (%r10), %xmm0
    movsd %xmm0, (%r8)
    movsd %xmm0, (%r9)
    add  $8, %r8
    add  $8, %r9
    add  $8, %r10
    add  $8, %r11
    inc  %rax
    cmp  %rcx, %rax
    jne  .Linit

/* rr = dot(r, r) */
    mov  W(%rsp), %rdi
    mov  W(%rsp), %rsi
    mov  N(%rsp), %rcx
    call Ldot
    movsd %xmm0, RR(%rsp)

/* iteration loop */
    mov  IT(%rsp), %rax
    mov  %rax, CNT(%rsp)
    test %rax, %rax
    jz   .Ldone
.Liter:
/* q = apply(p) */
    mov  P(%rsp), %rdi
    mov  Q(%rsp), %rsi
    call Lapply

/* pq = dot(p, q) ; alpha = rr / pq */
    mov  P(%rsp), %rdi
    mov  Q(%rsp), %rsi
    mov  N(%rsp), %rcx
    call Ldot
    movsd RR(%rsp), %xmm2
    divsd %xmm0, %xmm2         /* xmm2 = alpha */

/* x += alpha*p ; r -= alpha*q */
    mov  X(%rsp), %r8
    mov  W(%rsp), %r9
    mov  P(%rsp), %r10
    mov  Q(%rsp), %r11
    mov  N(%rsp), %rcx
    xor  %eax, %eax
.Laxpy:
    movsd (%r10), %xmm0
    mulsd %xmm2, %xmm0         /* alpha*p[i]   */
    movsd (%r8), %xmm1
    addsd %xmm0, %xmm1
    movsd %xmm1, (%r8)         /* x[i] += alpha*p[i] */
    movsd (%r11), %xmm0
    mulsd %xmm2, %xmm0         /* alpha*q[i]   */
    movsd (%r9), %xmm1
    subsd %xmm0, %xmm1
    movsd %xmm1, (%r9)         /* r[i] -= alpha*q[i] */
    add  $8, %r8
    add  $8, %r9
    add  $8, %r10
    add  $8, %r11
    inc  %rax
    cmp  %rcx, %rax
    jne  .Laxpy

/* rr_new = dot(r,r) ; beta = rr_new/rr ; rr = rr_new */
    mov  W(%rsp), %rdi
    mov  W(%rsp), %rsi
    mov  N(%rsp), %rcx
    call Ldot
    movsd RR(%rsp), %xmm1
    movsd %xmm0, RR(%rsp)
    divsd %xmm1, %xmm0         /* xmm0 = beta */

/* p = r + beta*p */
    mov  W(%rsp), %r9
    mov  P(%rsp), %r10
    mov  N(%rsp), %rcx
    xor  %eax, %eax
.Lpupd:
    movsd (%r10), %xmm1
    mulsd %xmm0, %xmm1
    addsd (%r9), %xmm1         /* r[i] + beta*p[i] */
    movsd %xmm1, (%r10)
    add  $8, %r9
    add  $8, %r10
    inc  %rax
    cmp  %rcx, %rax
    jne  .Lpupd

    decq CNT(%rsp)
    jnz  .Liter

.Ldone:
    movsd RR(%rsp), %xmm0
    add  $72, %rsp
    pop  %r15
    pop  %r14
    pop  %r13
    pop  %r12
    pop  %rbx
    pop  %rbp
    ret
    .size cg, .-cg

/* ------------------------------------------------------------------
   Lapply: v = 6u - neighbours  (stencil)
   in:  rdi = u, rsi = v
   uses constants: r12=nx r13=ny r14=nz r15=ny*nz
   clobbers: rax,rbx,rcx,rdx,rsi,rdi,r8-r11,xmm0,xmm5
------------------------------------------------------------------ */
    .align 16
Lapply:
    mov  %r15, %r10
    shl  $3, %r10              /* byte stride in i */
    mov  %r14, %r11
    shl  $3, %r11              /* byte stride in j */
    mov  %rdi, %rbx            /* pc = &u[c]  */
    mov  %rsi, %rdx            /* pv = &v[c]  */
    xor  %r8d, %r8d            /* i = 0       */
    xor  %r9d, %r9d            /* j = 0       */
    xor  %ecx, %ecx            /* k = 0       */
    movsd .LC6(%rip), %xmm5    /* 6.0         */
.Lapply_loop:
    movsd (%rbx), %xmm0
    mulsd %xmm5, %xmm0         /* 6*u[c]      */
/* i > 0 : subtract u[c - ny*nz] */
    test %r8, %r8
    jz   .Lasi0
    mov  %rbx, %rax
    sub  %r10, %rax
    subsd (%rax), %xmm0
.Lasi0:
/* i < nx-1 : subtract u[c + ny*nz] */
    lea  -1(%r12), %rax
    cmp  %r8, %rax
    je   .Lasi1
    mov  %rbx, %rax
    add  %r10, %rax
    subsd (%rax), %xmm0
.Lasi1:
/* j > 0 : subtract u[c - nz] */
    test %r9, %r9
    jz   .Lasj0
    mov  %rbx, %rax
    sub  %r11, %rax
    subsd (%rax), %xmm0
.Lasj0:
/* j < ny-1 : subtract u[c + nz] */
    lea  -1(%r13), %rax
    cmp  %r9, %rax
    je   .Lasj1
    mov  %rbx, %rax
    add  %r11, %rax
    subsd (%rax), %xmm0
.Lasj1:
/* k > 0 : subtract u[c-1] */
    test %rcx, %rcx
    jz   .Lask0
    subsd -8(%rbx), %xmm0
.Lask0:
/* k < nz-1 : subtract u[c+1] */
    lea  -1(%r14), %rax
    cmp  %rcx, %rax
    je   .Lask1
    subsd 8(%rbx), %xmm0
.Lask1:
    movsd %xmm0, (%rdx)
    add  $8, %rbx
    add  $8, %rdx
    inc  %rcx
    cmp  %r14, %rcx            /* k == nz ?   */
    jne  .Lapply_loop
    xor  %ecx, %ecx
    inc  %r9
    cmp  %r13, %r9             /* j == ny ?   */
    jne  .Lapply_loop
    xor  %r9d, %r9d
    inc  %r8
    cmp  %r12, %r8             /* i == nx ?   */
    jne  .Lapply_loop
    ret

/* ------------------------------------------------------------------
   Ldot: dot product, AVX (blocks of 4) + scalar tail
   in:  rdi = a, rsi = b, rcx = n      out: xmm0 = sum
   clobbers: rax,rcx,rdi,rsi,xmm0-2,ymm0-2
------------------------------------------------------------------ */
    .align 16
Ldot:
    vxorpd %ymm1, %ymm1, %ymm1
    mov  %rcx, %rax
    shr  $2, %rax              /* number of 4-double blocks */
    and  $3, %rcx              /* scalar tail count         */
    test %rax, %rax
    jz   .Ldred
.Ldblk:
    vmovupd (%rdi), %ymm0
    vmulpd (%rsi), %ymm0, %ymm0
    vaddpd %ymm0, %ymm1, %ymm1
    add  $32, %rdi
    add  $32, %rsi
    dec  %rax
    jnz  .Ldblk
.Ldred:
    vextractf128 $1, %ymm1, %xmm2
    vaddpd %xmm2, %xmm1, %xmm1
.Ldtail:
    test %rcx, %rcx
    jz   .Ldfin
.Ldtail_loop:
    movsd (%rdi), %xmm0
    mulsd (%rsi), %xmm0
    addsd %xmm0, %xmm1
    add  $8, %rdi
    add  $8, %rsi
    dec  %rcx
    jnz  .Ldtail_loop
.Ldfin:
    vunpckhpd %xmm1, %xmm1, %xmm0
    vaddsd %xmm0, %xmm1, %xmm0
    vzeroupper
    ret

    .section .rodata
    .align 8
.LC6:
    .double 6.0

    .section .note.GNU-stack,"",@progbits
