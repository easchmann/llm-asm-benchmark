/* cg(long nx, long ny, long nz, long iters,
      const double *b, double *x, double *work)
   CG for the 7-point Laplacian, zero Dirichlet boundary.
   work layout: r=work[0..n), p=work[n..2n), A*p=work[2n..3n),
   n = nx*ny*nz, point (i,j,k) at index (i*ny + j)*nz + k. */

    .text
    .globl cg
    .type  cg, @function
    .align 16

/* ------------------------------------------------------------------
   MATVEC : dst[.] = A * src[.] for every point.
   In: %r10 = src, dst base read from 40(%rsp).
   Uses r12=nz r13=ny r14=ny*nz r15=nx (preserved).
   Clobbers: rax rcx rdx rsi rdi r8 r9 rbp r11 xmm0.                */
.macro MATVEC
    mov 40(%rsp), %r11         # dst base
    mov %r12, %rax
    shl $3, %rax               # rax = 8*nz      (j stride, bytes)
    mov %r14, %rdx
    shl $3, %rdx               # rdx = 8*ny*nz   (i stride, bytes)
    mov %r10, %rsi
    mov %r11, %rdi
    xor %r8, %r8               # i = 0
.LMi\@:
    cmp %r15, %r8
    jae .LMd\@
    xor %r9, %r9               # j = 0
.LMj\@:
    cmp %r13, %r9
    jae .LMjd\@
    xor %rcx, %rcx             # k = 0
.LMk\@:
    cmp %r12, %rcx
    jae .LMkd\@
    vmovsd (%rsi), %xmm0
    vmulsd SIX(%rip), %xmm0, %xmm0
    test %rcx, %rcx            # k > 0 : subtract p[s-1]
    jz .LMn2\@
    vsubsd -8(%rsi), %xmm0, %xmm0
.LMn2\@:
    lea 1(%rcx), %rbp          # k < nz-1 : subtract p[s+1]
    cmp %r12, %rbp
    jae .LMn3\@
    vsubsd 8(%rsi), %xmm0, %xmm0
.LMn3\@:
    test %r9, %r9              # j > 0 : subtract p[s-nz]
    jz .LMn4\@
    mov %rsi, %rbp
    sub %rax, %rbp
    vsubsd (%rbp), %xmm0, %xmm0
.LMn4\@:
    lea 1(%r9), %rbp           # j < ny-1 : subtract p[s+nz]
    cmp %r13, %rbp
    jae .LMn5\@
    mov %rsi, %rbp
    add %rax, %rbp
    vsubsd (%rbp), %xmm0, %xmm0
.LMn5\@:
    test %r8, %r8              # i > 0 : subtract p[s-ny*nz]
    jz .LMn6\@
    mov %rsi, %rbp
    sub %rdx, %rbp
    vsubsd (%rbp), %xmm0, %xmm0
.LMn6\@:
    lea 1(%r8), %rbp           # i < nx-1 : subtract p[s+ny*nz]
    cmp %r15, %rbp
    jae .LMn7\@
    mov %rsi, %rbp
    add %rdx, %rbp
    vsubsd (%rbp), %xmm0, %xmm0
.LMn7\@:
    vmovsd %xmm0, (%rdi)
    add $8, %rsi
    add $8, %rdi
    inc %rcx
    jmp .LMk\@
.LMkd\@:
    inc %r9
    jmp .LMj\@
.LMjd\@:
    inc %r8
    jmp .LMi\@
.LMd\@:
.endm

/* ------------------------------------------------------------------
   DOT aa, bb : %xmm0 = sum aa[i]*bb[i] over n elements (%rbx = n).
   Clobbers: %rcx, %rsi, %rdi, %xmm0, %xmm1.                        */
.macro DOT aa, bb
    vxorpd %xmm0, %xmm0, %xmm0
    mov %rbx, %rcx
.LDt\@:
    test %rcx, %rcx
    jz .LDd\@
    vmovsd (\aa), %xmm1
    vmulsd (\bb), %xmm1, %xmm1
    vaddsd %xmm1, %xmm0, %xmm0
    add $8, \aa
    add $8, \bb
    dec %rcx
    jmp .LDt\@
.LDd\@:
.endm

/* ------------------------------------------------------------------
   AXPY dd, ss, cc, op : dd[i] = dd[i] op cc * ss[i]  (%rbx = n).
   Clobbers: %rcx, %rsi, %rdi, %xmm0, %xmm1.                        */
.macro AXPY dd, ss, cc, op
    mov %rbx, %rcx
.LAt\@:
    test %rcx, %rcx
    jz .LAd\@
    vmovsd (\ss), %xmm1
    vmulsd \cc, %xmm1, %xmm1
    vmovsd (\dd), %xmm0
    \op %xmm1, %xmm0, %xmm0
    vmovsd %xmm0, (\dd)
    add $8, \dd
    add $8, \ss
    dec %rcx
    jmp .LAt\@
.LAd\@:
.endm

/* ------------------------------------------------------------------
   PUPD : p[i] = r[i] + beta * p[i]   (%rbx = n, beta in %xmm4).
   Note: p_{m+1} = r_{m+1} + beta * p_m  (NOT p + beta*r!).
   Clobbers: %rcx, %rsi, %rdi, %xmm0, %xmm1.                        */
.macro PUPD
    mov 24(%rsp), %rsi         # r
    mov 48(%rsp), %rdi         # p
    mov %rbx, %rcx
.LPu\@:
    test %rcx, %rcx
    jz .LPd\@
    vmovsd (%rsi), %xmm0
    vmovsd (%rdi), %xmm1
    vmulsd %xmm4, %xmm1, %xmm1
    vaddsd %xmm1, %xmm0, %xmm0
    vmovsd %xmm0, (%rdi)
    add $8, %rsi
    add $8, %rdi
    dec %rcx
    jmp .LPu\@
.LPd\@:
.endm

cg:
    push %rbx
    push %rbp
    push %r12
    push %r13
    push %r14
    push %r15
    sub $88, %rsp

    /* frame: 0:iters 8:b 16:x 24:work(r) 32:n 40:ap(=work+2n)
              48:p(=work+n) 72:rr                                */
    mov %rdi, %r15              # nx
    mov %rsi, %r13              # ny
    mov %rdx, %r12              # nz
    mov %rsi, %r14
    imul %rdx, %r14             # ny*nz
    mov %r14, %rbx
    imul %r15, %rbx             # n = nx*ny*nz
    mov %rcx, 0(%rsp)           # iters
    mov %r8, 8(%rsp)            # b
    mov %r9, 16(%rsp)           # x
    mov 144(%rsp), %rax         # work (1st stack arg)
    mov %rax, 24(%rsp)
    lea (%rax,%rbx,8), %rax
    lea (%rax,%rbx,8), %rax
    mov %rax, 40(%rsp)          # ap = work + 2n
    mov 24(%rsp), %rax
    lea (%rax,%rbx,8), %rax
    mov %rax, 48(%rsp)          # p = work + n

    /* ap = A x */
    mov 16(%rsp), %r10
    MATVEC

    /* r = b - ap ; p = r ; rr = r.r */
    mov 8(%rsp), %rsi           # b
    mov 40(%rsp), %rdi          # ap
    mov 24(%rsp), %r8           # r
    mov 48(%rsp), %r9           # p
    vxorpd %xmm0, %xmm0, %xmm0
    mov %rbx, %rcx
.Lin1:
    test %rcx, %rcx
    jz .Lin2
    vmovsd (%rsi), %xmm1
    vsubsd (%rdi), %xmm1, %xmm1
    vmovsd %xmm1, (%r8)
    vmovsd %xmm1, (%r9)
    vmulsd %xmm1, %xmm1, %xmm2
    vaddsd %xmm2, %xmm0, %xmm0
    add $8, %rsi
    add $8, %rdi
    add $8, %r8
    add $8, %r9
    dec %rcx
    jmp .Lin1
.Lin2:
    movsd %xmm0, 72(%rsp)       # rr = r0.r0

.Liter:
    mov 0(%rsp), %rcx
    test %rcx, %rcx
    jz .Lret
    dec %rcx
    mov %rcx, 0(%rsp)
    movsd 72(%rsp), %xmm0
    comisd ZERO(%rip), %xmm0
    je .Lret                    # rr == 0: already converged

    /* ap = A p */
    mov 48(%rsp), %r10
    MATVEC

    /* pAp = p.ap */
    mov 48(%rsp), %rsi
    mov 40(%rsp), %rdi
    DOT %rsi, %rdi

    /* alpha = rr / pAp */
    movsd 72(%rsp), %xmm3
    vdivsd %xmm0, %xmm3, %xmm3

    /* x += alpha * p */
    mov 16(%rsp), %rsi
    mov 48(%rsp), %rdi
    AXPY %rsi, %rdi, %xmm3, vaddsd

    /* r -= alpha * ap */
    mov 24(%rsp), %rsi
    mov 40(%rsp), %rdi
    AXPY %rsi, %rdi, %xmm3, vsubsd

    /* rr_new = r.r */
    mov 24(%rsp), %rsi
    mov 24(%rsp), %rdi
    DOT %rsi, %rdi

    /* beta = rr_new / rr ; save rr_new */
    movsd 72(%rsp), %xmm1
    vdivsd %xmm1, %xmm0, %xmm4
    movsd %xmm0, 72(%rsp)

    /* p = r + beta * p */
    PUPD

    jmp .Liter

.Lret:
    movsd 72(%rsp), %xmm0
    add $88, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbp
    pop %rbx
    ret
.size cg, .-cg

    .section .rodata
SIX:
    .double 6.0
ZERO:
    .double 0.0

    .section .note.GNU-stack,"",@progbits
