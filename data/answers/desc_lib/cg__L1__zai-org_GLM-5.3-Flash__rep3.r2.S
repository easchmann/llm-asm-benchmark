/*
 * double cg(long nx, long ny, long nz, long iters,
 *           const double *b, double *x, double *work)  (System V AMD64)
 *
 * args: nx=rdi, ny=rsi, nz=rdx, iters=rcx, b=r8, x=r9, work=[rsp+88]
 *
 * work layout:  q = work[0..n)      (result of A applied to a vector)
 *               r = work[n..2n)     (residual)
 *               p = work[2n..3n)    (search direction)
 *
 * A(u)[i,j,k] = 6u - u[i-1,j,k] - u[i+1,j,k] - u[i,j-1,k]
 *                    - u[i,j+1,k] - u[i,j,k-1] - u[i,j,k+1]
 * (neighbours outside the grid are omitted).  A is applied by first writing
 * 6*u everywhere and then, for every pair of adjacent rows (in every
 * dimension), subtracting each row's neighbour's values from the other one:
 * for a pair (qa,qb): q_a -= src(q_b) and q_b -= src(q_a).
 *
 * All 256-bit vector arithmetic is done register-to-register; memory is
 * accessed only through vmovupd/vmovsd (no alignment requirement), and
 * broadcast vectors are built with vpermilpd/vinsertf128.
 */
    .text
    .globl cg
    .type cg, @function
cg:
    push %rbx
    push %rbp
    push %r12
    push %r13
    push %r14
    push %r15
    sub  $32, %rsp                 /* [rsp+16] = iters */

    mov  %rcx, 16(%rsp)            /* iters */
    mov  %r9,  %r13                /* x */
    mov  %r9,  %r12                /* source vector for A (initially x) */
    mov  %r8,  %r11                /* b */
    mov  %rdi, %r10
    imul %rsi, %r10
    imul %rdx, %r10
    shl  $3,   %r10                /* r10 = n*8 = bytes per array */
    mov  %rsi, %rbx
    imul %rdx, %rbx
    shl  $3,   %rbx                /* rbx = i-stride in bytes (ny*nz*8) */
    mov  %rdx, %rbp
    shl  $3,   %rbp                /* rbp = j-stride in bytes (nz*8) */
    mov  88(%rsp), %r14            /* work (7th arg) */

    lea  .Lr_bq(%rip), %r15
    jmp  .LcomputeA                /* q = A(x) ; src = x */

/* ---------------- r = b - q ------------------------------------------ */
.Lr_bq:
    mov  %r11, %rdi                /* b */
    mov  %r14, %rdx                /* q */
    lea  (%r14,%r10), %rcx         /* r destination */
    mov  %r10, %rsi
1:  cmp  $32, %rsi
    jb   2f
    vmovupd (%rdi), %ymm0
    vmovupd (%rdx), %ymm1
    vsubpd %ymm1, %ymm0, %ymm0
    vmovupd %ymm0, (%rcx)
    add  $32, %rdi
    add  $32, %rdx
    add  $32, %rcx
    sub  $32, %rsi
    jmp  1b
2:  test %rsi, %rsi
    jz   3f
    vmovsd (%rdi), %xmm0
    vmovsd (%rdx), %xmm1
    vsubsd %xmm1, %xmm0, %xmm0
    vmovsd %xmm0, (%rcx)
    add  $8, %rdi
    add  $8, %rdx
    add  $8, %rcx
    sub  $8, %rsi
    jmp  2b

/* ---------------- p = r ---------------------------------------------- */
3:  lea  (%r14,%r10), %rdx         /* r */
    lea  (%r14,%r10,2), %rcx       /* p */
    mov  %r10, %rsi
4:  cmp  $32, %rsi
    jb   5f
    vmovupd (%rdx), %ymm0
    vmovupd %ymm0, (%rcx)
    add  $32, %rdx
    add  $32, %rcx
    sub  $32, %rsi
    jmp  4b
5:  test %rsi, %rsi
    jz   6f
    vmovsd (%rdx), %xmm0
    vmovsd %xmm0, (%rcx)
    add  $8, %rdx
    add  $8, %rcx
    sub  $8, %rsi
    jmp  5b

/* ---------------- rr = r.r ------------------------------------------- */
6:  lea  (%r14,%r10), %rdi
    mov  %rdi, %rsi
    vxorpd %ymm8, %ymm8, %ymm8
    vxorpd %xmm10, %xmm10, %xmm10
    mov  %r10, %rax
7:  cmp  $32, %rax
    jb   8f
    vmovupd (%rdi), %ymm0
    vmovupd (%rsi), %ymm1
    vmulpd %ymm1, %ymm0, %ymm0
    vaddpd %ymm0, %ymm8, %ymm8
    add  $32, %rdi
    add  $32, %rsi
    sub  $32, %rax
    jmp  7b
8:  test %rax, %rax
    jz   9f
    vmovsd (%rdi), %xmm0
    vmovsd (%rsi), %xmm1
    vmulsd %xmm1, %xmm0, %xmm0
    vaddsd %xmm0, %xmm10, %xmm10
    add  $8, %rdi
    add  $8, %rsi
    sub  $8, %rax
    jmp  8b
9:  vextractf128 $1, %ymm8, %xmm0
    vaddpd %xmm8, %xmm0, %xmm0
    vpermilpd $1, %xmm0, %xmm1
    vaddsd %xmm1, %xmm0, %xmm0
    vaddsd %xmm10, %xmm0, %xmm0
    vmovaps %xmm0, %xmm6           /* rr */
    lea  (%r14,%r10,2), %r12       /* iteration source = p */

/* ================= main CG loop ====================================== */
.Ltop:
    mov  16(%rsp), %rcx
    test %rcx, %rcx
    jz   .Lfin
    dec  %rcx
    mov  %rcx, 16(%rsp)
    lea  .Lbody(%rip), %r15
    jmp  .LcomputeA                /* q = A(p) */

.Lbody:
/* ---- pdot = p.q ---- */
    mov  %r12, %rdi
    mov  %r14, %rsi
    vxorpd %ymm8, %ymm8, %ymm8
    vxorpd %xmm10, %xmm10, %xmm10
    mov  %r10, %rax
10: cmp  $32, %rax
    jb   11f
    vmovupd (%rdi), %ymm0
    vmovupd (%rsi), %ymm1
    vmulpd %ymm1, %ymm0, %ymm0
    vaddpd %ymm0, %ymm8, %ymm8
    add  $32, %rdi
    add  $32, %rsi
    sub  $32, %rax
    jmp  10b
11: test %rax, %rax
    jz   12f
    vmovsd (%rdi), %xmm0
    vmovsd (%rsi), %xmm1
    vmulsd %xmm1, %xmm0, %xmm0
    vaddsd %xmm0, %xmm10, %xmm10
    add  $8, %rdi
    add  $8, %rsi
    sub  $8, %rax
    jmp  11b
12: vextractf128 $1, %ymm8, %xmm0
    vaddpd %xmm8, %xmm0, %xmm0
    vpermilpd $1, %xmm0, %xmm1
    vaddsd %xmm1, %xmm0, %xmm0
    vaddsd %xmm10, %xmm0, %xmm0
    vmovaps %xmm0, %xmm5           /* pdot */

/* ---- alpha = rr / pdot ; alpha vector ---- */
    vdivsd %xmm5, %xmm6, %xmm3
    vpermilpd $0, %xmm3, %xmm4
    vinsertf128 $1, %xmm4, %ymm4, %ymm4

/* ---- x += alpha*p ; r -= alpha*q ---- */
    mov  %r13, %rdi                /* x */
    mov  %r12, %rsi                /* p */
    mov  %r14, %rdx                /* q */
    lea  (%r14,%r10), %rcx         /* r */
    mov  %r10, %rax
13: cmp  $32, %rax
    jb   14f
    vmovupd (%rsi), %ymm0
    vmulpd %ymm4, %ymm0, %ymm0     /* alpha*p */
    vmovupd (%rdi), %ymm1
    vaddpd %ymm0, %ymm1, %ymm1
    vmovupd %ymm1, (%rdi)          /* x += alpha*p */
    vmovupd (%rdx), %ymm1
    vmulpd %ymm4, %ymm1, %ymm1     /* alpha*q */
    vmovupd (%rcx), %ymm2
    vsubpd %ymm1, %ymm2, %ymm2
    vmovupd %ymm2, (%rcx)          /* r -= alpha*q */
    add  $32, %rdi
    add  $32, %rsi
    add  $32, %rdx
    add  $32, %rcx
    sub  $32, %rax
    jmp  13b
14: test %rax, %rax
    jz   15f
    vmovsd (%rsi), %xmm0
    vmulsd %xmm3, %xmm0, %xmm0
    vmovsd (%rdi), %xmm1
    vaddsd %xmm0, %xmm1, %xmm1
    vmovsd %xmm1, (%rdi)
    vmovsd (%rdx), %xmm1
    vmulsd %xmm3, %xmm1, %xmm1
    vmovsd (%rcx), %xmm2
    vsubsd %xmm1, %xmm2, %xmm2
    vmovsd %xmm2, (%rcx)
    add  $8, %rdi
    add  $8, %rsi
    add  $8, %rdx
    add  $8, %rcx
    sub  $8, %rax
    jmp  14b

/* ---- rrn = r.r ---- */
15: lea  (%r14,%r10), %rdi
    mov  %rdi, %rsi
    vxorpd %ymm8, %ymm8, %ymm8
    vxorpd %xmm10, %xmm10, %xmm10
    mov  %r10, %rax
16: cmp  $32, %rax
    jb   17f
    vmovupd (%rdi), %ymm0
    vmovupd (%rsi), %ymm1
    vmulpd %ymm1, %ymm0, %ymm0
    vaddpd %ymm0, %ymm8, %ymm8
    add  $32, %rdi
    add  $32, %rsi
    sub  $32, %rax
    jmp  16b
17: test %rax, %rax
    jz   18f
    vmovsd (%rdi), %xmm0
    vmovsd (%rsi), %xmm1
    vmulsd %xmm1, %xmm0, %xmm0
    vaddsd %xmm0, %xmm10, %xmm10
    add  $8, %rdi
    add  $8, %rsi
    sub  $8, %rax
    jmp  17b
18: vextractf128 $1, %ymm8, %xmm0
    vaddpd %xmm8, %xmm0, %xmm0
    vpermilpd $1, %xmm0, %xmm1
    vaddsd %xmm1, %xmm0, %xmm0
    vaddsd %xmm10, %xmm0, %xmm0
    vmovaps %xmm0, %xmm7           /* rrn */

/* ---- beta = rrn / rr ; beta vector ---- */
    vdivsd %xmm6, %xmm7, %xmm5
    vpermilpd $0, %xmm5, %xmm4
    vinsertf128 $1, %xmm4, %ymm4, %ymm4

/* ---- p = r + beta*p ---- */
    mov  %r12, %rdi                /* p */
    lea  (%r14,%r10), %rsi         /* r */
    mov  %r10, %rax
19: cmp  $32, %rax
    jb   20f
    vmovupd (%rdi), %ymm0
    vmulpd %ymm4, %ymm0, %ymm0
    vmovupd (%rsi), %ymm1
    vaddpd %ymm1, %ymm0, %ymm0
    vmovupd %ymm0, (%rdi)
    add  $32, %rdi
    add  $32, %rsi
    sub  $32, %rax
    jmp  19b
20: test %rax, %rax
    jz   21f
    vmovsd (%rdi), %xmm0
    vmulsd %xmm5, %xmm0, %xmm0
    vmovsd (%rsi), %xmm1
    vaddsd %xmm1, %xmm0, %xmm0
    vmovsd %xmm0, (%rdi)
    add  $8, %rdi
    add  $8, %rsi
    sub  $8, %rax
    jmp  20b
21: vmovaps %xmm7, %xmm6           /* rr = rrn */
    jmp  .Ltop

.Lfin:
    vmovaps %xmm6, %xmm0
    vzeroupper
    add  $32, %rsp
    pop  %r15
    pop  %r14
    pop  %r13
    pop  %r12
    pop  %rbp
    pop  %rbx
    ret

/* =======================================================================
 * .LcomputeA :  q[] = A(src)         (entered via jmp, returns via *%r15)
 *   in :  r12 = src base, r14 = q base (== work), r10 = n*8,
 *         rbx = i-stride, rbp = j-stride
 *   out:  q = 6*src - src(i-1) - src(i+1) - src(j-1) - src(j+1)
 *              - src(k-1) - src(k+1)   (out-of-grid neighbours omitted)
 *   clobbers: rax, rcx, rdx, rsi, rdi, r8, r9, ymm0/1/2/5
 * ======================================================================= */
.LcomputeA:
/* ---- q = 6 * src ---- */
    mov  %r12, %rsi
    mov  %r14, %rdi
    mov  %r10, %rax
    vmovupd .Lc6(%rip), %ymm5
22: cmp  $32, %rax
    jb   23f
    vmovupd (%rsi), %ymm0
    vmulpd %ymm5, %ymm0, %ymm0
    vmovupd %ymm0, (%rdi)
    add  $32, %rsi
    add  $32, %rdi
    sub  $32, %rax
    jmp  22b
23: test %rax, %rax
    jz   24f
    vmovsd (%rsi), %xmm0
    vmulpd .Lc6(%rip), %xmm0, %xmm1
    vmovsd %xmm1, (%rdi)           /* store 6*src, not src */
    add  $8, %rsi
    add  $8, %rdi
    sub  $8, %rax
    jmp  23b
24:
/* delta (r8) = src - q, so src[k] is addressed as (qaddr,%r8) */
    mov  %r12, %r8
    sub  %r14, %r8

/* ---- i direction: for every adjacent plane pair ---------------------- */
    mov  %r10, %rax
    xor  %edx, %edx
    div  %rbx                      /* nx */
    mov  %rax, %rcx
    dec  %rcx                      /* pairs = nx-1 */
    jz   30f
    mov  %r14, %rdi                /* qa = q */
25: lea  (%rdi,%rbx), %rdx         /* qb = qa + plane */
26: mov  %rdx, %rax
    sub  %rdi, %rax
    cmp  $32, %rax
    jb   27f
    vmovupd (%rdx,%r8), %ymm1      /* src(qb) */
    vmovupd (%rdi,%r8), %ymm2      /* src(qa) */
    vmovupd (%rdi), %ymm0
    vsubpd %ymm1, %ymm0, %ymm0
    vmovupd %ymm0, (%rdi)          /* q_a -= src(q_b) */
    vmovupd (%rdx), %ymm0
    vsubpd %ymm2, %ymm0, %ymm0
    vmovupd %ymm0, (%rdx)          /* q_b -= src(q_a) */
    add  $32, %rdi
    add  $32, %rdx
    jmp  26b
27: cmp  %rdx, %rdi
    jae  28f
    vmovsd (%rdx,%r8), %xmm1       /* src(qb) */
    vmovsd (%rdi), %xmm0
    vsubsd %xmm1, %xmm0, %xmm0
    vmovsd %xmm0, (%rdi)
    vmovsd (%rdi,%r8), %xmm1       /* src(qa) */
    vmovsd (%rdx), %xmm0
    vsubsd %xmm1, %xmm0, %xmm0
    vmovsd %xmm0, (%rdx)
    add  $8, %rdi
    add  $8, %rdx
    jmp  27b
28: dec  %rcx
    jnz  25b

/* ---- j direction: for every adjacent row pair inside each plane ------ */
30: mov  %rbx, %rax
    xor  %edx, %edx
    div  %rbp                      /* ny = plane / row */
    mov  %rax, %rsi
    mov  %r10, %rax
    xor  %edx, %edx
    div  %rbx                      /* nx */
    mov  %rax, %rcx
    mov  %r14, %rdi
31: mov  %rsi, %rax
    dec  %rax                      /* pairs = ny-1 */
32: test %rax, %rax
    jz   36f
    lea  (%rdi,%rbp), %rdx         /* qb = qa + row */
33: mov  %rdx, %r9
    sub  %rdi, %r9
    cmp  $32, %r9
    jb   38f
    vmovupd (%rdx,%r8), %ymm1      /* src(qb) */
    vmovupd (%rdi,%r8), %ymm2      /* src(qa) */
    vmovupd (%rdi), %ymm0
    vsubpd %ymm1, %ymm0, %ymm0
    vmovupd %ymm0, (%rdi)          /* q_a -= src(q_b) */
    vmovupd (%rdx), %ymm0
    vsubpd %ymm2, %ymm0, %ymm0
    vmovupd %ymm0, (%rdx)          /* q_b -= src(q_a) */
    add  $32, %rdi
    add  $32, %rdx
    jmp  33b
38: cmp  %rdx, %rdi
    jae  37f
    vmovsd (%rdx,%r8), %xmm1
    vmovsd (%rdi), %xmm0
    vsubsd %xmm1, %xmm0, %xmm0
    vmovsd %xmm0, (%rdi)
    vmovsd (%rdi,%r8), %xmm1
    vmovsd (%rdx), %xmm0
    vsubsd %xmm1, %xmm0, %xmm0
    vmovsd %xmm0, (%rdx)
    add  $8, %rdi
    add  $8, %rdx
    jmp  38b
37: dec  %rax
    jmp  32b
36: add  %rbp, %rdi                /* skip to row 0 of next plane */
    dec  %rcx
    jnz  31b

/* ---- k direction: neighbouring elements inside each row -------------- */
39: lea  (%r14,%r8), %rsi          /* src row pointer */
    mov  %r14, %rdi                /* q row pointer */
    lea  (%r14,%r10), %r8          /* q end */
    lea  -40(%rbp), %rcx           /* vector limit for k -> k+1 */
    lea  -32(%rbp), %rdx           /* vector limit for k -> k-1 */
    lea  -16(%rbp), %r9            /* scalar limit for k -> k+1 */
40: cmp  %r8, %rdi
    jae  49f
    xor  %eax, %eax                /* d = byte offset within row */
41: cmp  %rcx, %rax                /* q[k] -= src[k+1], vector blocks */
    jg   43f
    vmovupd 8(%rsi,%rax), %ymm1
    vmovupd (%rdi,%rax), %ymm0
    vsubpd %ymm1, %ymm0, %ymm0
    vmovupd %ymm0, (%rdi,%rax)
    add  $32, %rax
    jmp  41b
43: cmp  %r9, %rax                 /* q[k] -= src[k+1], scalar tail */
    jg   44f
    vmovsd 8(%rsi,%rax), %xmm1
    vmovsd (%rdi,%rax), %xmm0
    vsubsd %xmm1, %xmm0, %xmm0
    vmovsd %xmm0, (%rdi,%rax)
    add  $8, %rax
    jmp  43b
44: mov  $8, %eax
45: cmp  %rdx, %rax                /* q[k] -= src[k-1], vector blocks */
    jg   46f
    vmovupd -8(%rsi,%rax), %ymm1
    vmovupd (%rdi,%rax), %ymm0
    vsubpd %ymm1, %ymm0, %ymm0
    vmovupd %ymm0, (%rdi,%rax)
    add  $32, %rax
    jmp  45b
46: cmp  %rbp, %rax                /* q[k] -= src[k-1], scalar tail */
    jge  48f
    vmovsd -8(%rsi,%rax), %xmm1
    vmovsd (%rdi,%rax), %xmm0
    vsubsd %xmm1, %xmm0, %xmm0
    vmovsd %xmm0, (%rdi,%rax)
    add  $8, %rax
    jmp  46b
48: add  %rbp, %rdi
    add  %rbp, %rsi
    jmp  40b
49: jmp  *%r15

    .section .rodata
    .balign 32
.Lc6:
    .double 6.0, 6.0, 6.0, 6.0

    .section .note.GNU-stack,"",@progbits
