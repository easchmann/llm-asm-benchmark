/* mm3: computes G = (A*B) * (C*D)
   ni=rdi nj=rsi nk=rdx nl=rcx nm=r8 E=r9, stack args: A,B,F,C,D,G
   Uses E = ni x ni? no: E = ni x nj (A*B), F = nj x nl (C*D), G = ni x nl */

    .text
    .globl mm3
    .type  mm3, @function

/* PROD xb, yb, zb, ps, rs, qs :
   X = Y * Z, where X is p x q, Y is p x r, Z is r x q (row-major).
   xb/yb/zb are memory locations holding the base pointers,
   ps/rs/qs hold p, r, q.
   Clobbers: rax rbx rbp rsi rdi rdx rcx r9 r10 r11 r12 r13 r14 r15, ymm0-2. */
.macro PROD xb, yb, zb, ps, rs, qs
    mov    \qs, %r11             /* q */
    lea    (,%r11,8), %rax       /* q8 = 8*q (X row stride, Z row stride) */
    mov    %r11, %r10
    and    $-4, %r10             /* q4 = q & -4 */
    mov    \xb, %r13             /* current row of X */
    mov    \yb, %r14             /* current row of Y */
    mov    \zb, %r12             /* base of Z */
    mov    \rs, %r9
    sal    $3, %r9               /* ystride = 8*r */
    mov    \ps, %rbx             /* rows remaining */
0:  /* ---- zero row i of X (contents undefined) ---- */
    vxorps %ymm0, %ymm0, %ymm0
    mov    %r13, %rdi
    mov    %r10, %rcx
    test   %rcx, %rcx
    jz     2f
1:  vmovups %ymm0, (%rdi)
    add    $32, %rdi
    sub    $4, %rcx
    jnz    1b
2:  mov    %r11, %rcx            /* scalar tail: q - q4 elements */
    sub    %r10, %rcx
    jz     4f
3:  vmovsd %xmm0, (%rdi)
    add    $8, %rdi
    dec    %rcx
    jnz    3b
4:  /* ---- X[i][:] += Y[i][k] * Z[k][:] for k = 0..r-1 ---- */
    mov    %r12, %r15            /* current row of Z */
    mov    %r14, %rsi            /* &Y[i][k] */
    lea    (%r14,%r9,1), %rdx    /* end of Y row i */
5:  vmovsd (%rsi), %xmm0
    vbroadcastsd %xmm0, %ymm0
    mov    %r13, %rdi
    lea    (%r13,%r10,8), %rcx   /* end of vector part of X row */
    cmp    %rcx, %rdi
    je     8f
6:  vmovups (%rdi), %ymm1
    vmovups (%r15), %ymm2
    vmulpd %ymm0, %ymm2, %ymm2
    vaddpd %ymm2, %ymm1, %ymm1
    vmovups %ymm1, (%rdi)
    add    $32, %rdi
    add    $32, %r15
    cmp    %rcx, %rdi
    jb     6b
8:  mov    %r11, %rcx
    sub    %r10, %rcx
    jz     10f
9:  vmovsd (%r15), %xmm1
    vmulsd %xmm0, %xmm1, %xmm1
    vaddsd (%rdi), %xmm1, %xmm1
    vmovsd %xmm1, (%rdi)
    add    $8, %rdi
    add    $8, %r15
    dec    %rcx
    jnz    9b
10: add    $8, %rsi              /* next Y element */
    cmp    %rdx, %rsi
    jb     5b
    /* row i done: advance pointers */
    add    %r9, %r14             /* next row of Y */
    add    %rax, %r13            /* next row of X */
    dec    %rbx
    jnz    0b
.endm

mm3:
    push   %rbx
    push   %rbp
    push   %r12
    push   %r13
    push   %r14
    push   %r15
    /* stash the register arguments for later products */
    push   %rdi                  /* ni        at  40(%rsp) */
    push   %rsi                  /* nj        at  32(%rsp) */
    push   %rdx                  /* nk        at  24(%rsp) */
    push   %rcx                  /* nl        at  16(%rsp) */
    push   %r8                   /* nm        at   8(%rsp) */
    push   %r9                   /* E pointer at   0(%rsp) */

    /* Stack frame now (offsets from rsp):
        0: E     8: nm    16: nl    24: nk    32: nj    40: ni
       48..88: saved rbx,rbp,r12,r13,r14,r15
       96: return address
      104: A   112: B   120: F   128: C   136: D   144: G            */

    /* E = A * B : p = ni, r = nk, q = nj */
    PROD 0(%rsp), 104(%rsp), 112(%rsp), 40(%rsp), 24(%rsp), 32(%rsp)

    /* F = C * D : p = nj, r = nm, q = nl */
    PROD 120(%rsp), 128(%rsp), 136(%rsp), 32(%rsp), 8(%rsp), 16(%rsp)

    /* G = E * F : p = ni, r = nj, q = nl */
    PROD 144(%rsp), 0(%rsp), 120(%rsp), 40(%rsp), 32(%rsp), 16(%rsp)

    vzeroupper
    pop    %r9
    pop    %r8
    pop    %rcx
    pop    %rdx
    pop    %rsi
    pop    %rdi
    pop    %r15
    pop    %r14
    pop    %r13
    pop    %r12
    pop    %rbp
    pop    %rbx
    ret

    .size mm3, .-mm3
