/*
 * double cg(long nx, long ny, long nz, long iters,
 *           const double *b, double *x, double *work)
 *
 * Conjugate gradient for the 7-point Laplacian-style operator in apply().
 * No calls to other functions: the stencil "subroutine" is entered with a
 * jmp and returns through an indirect jmp via a return-address slot.
 * All scalar arithmetic follows the reference order to match rounding.
 */

    .equ S_NX,    0
    .equ S_NY,    8
    .equ S_NZ,   16
    .equ S_IT,   24
    .equ S_B,    32
    .equ S_X,    40
    .equ S_N,    48
    .equ S_R,    56
    .equ S_P,    64
    .equ S_Q,    72
    .equ S_RR,   80
    .equ S_RET,  88
    .equ S_APIN, 96
    .equ S_APOUT,104
    .equ FRAME, 112

    .text
    .globl cg
    .type cg, @function
cg:
    push %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    sub $FRAME, %rsp

    mov %rdi, S_NX(%rsp)
    mov %rsi, S_NY(%rsp)
    mov %rdx, S_NZ(%rsp)
    mov %rcx, S_IT(%rsp)
    mov %r8,  S_B(%rsp)
    mov %r9,  S_X(%rsp)

    /* n = nx*ny*nz */
    mov S_NX(%rsp), %rax
    imul S_NY(%rsp), %rax
    imul S_NZ(%rsp), %rax
    mov %rax, S_N(%rsp)

    /* r = work, p = work + n, q = work + 2n */
    mov 168(%rsp), %rdx          /* 7th argument: work */
    lea (%rdx,%rax,8), %rcx      /* p */
    lea (%rcx,%rax,8), %rsi      /* q */
    mov %rdx, S_R(%rsp)
    mov %rcx, S_P(%rsp)
    mov %rsi, S_Q(%rsp)

    /* q = A x */
    mov S_X(%rsp), %rax
    mov %rax, S_APIN(%rsp)
    mov S_Q(%rsp), %rax
    mov %rax, S_APOUT(%rsp)
    lea ret_a(%rip), %rax
    mov %rax, S_RET(%rsp)
    jmp apply
ret_a:

    /* r = b - q ; p = r */
    mov S_B(%rsp), %rsi
    mov S_Q(%rsp), %rdx
    mov S_R(%rsp), %rdi
    mov S_P(%rsp), %r8
    mov S_N(%rsp), %rcx
    xor %rax, %rax
init_lp:
    movsd (%rsi,%rax,8), %xmm0
    subsd (%rdx,%rax,8), %xmm0
    movsd %xmm0, (%rdi,%rax,8)
    movsd %xmm0, (%r8,%rax,8)
    inc %rax
    cmp %rcx, %rax
    jl init_lp

    /* rr = dot(r, r) */
    mov S_R(%rsp), %rsi
    mov S_N(%rsp), %rcx
    xorpd %xmm0, %xmm0
    xor %rax, %rax
dot0:
    movsd (%rsi,%rax,8), %xmm1
    mulsd (%rsi,%rax,8), %xmm1
    addsd %xmm1, %xmm0
    inc %rax
    cmp %rcx, %rax
    jl dot0
    movsd %xmm0, S_RR(%rsp)

    cmpq $0, S_IT(%rsp)
    jle done

iter:
    /* q = A p */
    mov S_P(%rsp), %rax
    mov %rax, S_APIN(%rsp)
    mov S_Q(%rsp), %rax
    mov %rax, S_APOUT(%rsp)
    lea ret_b(%rip), %rax
    mov %rax, S_RET(%rsp)
    jmp apply
ret_b:

    /* pq = dot(p, q) */
    mov S_P(%rsp), %rsi
    mov S_Q(%rsp), %rdx
    mov S_N(%rsp), %rcx
    xorpd %xmm0, %xmm0
    xor %rax, %rax
dot1:
    movsd (%rsi,%rax,8), %xmm1
    mulsd (%rdx,%rax,8), %xmm1
    addsd %xmm1, %xmm0
    inc %rax
    cmp %rcx, %rax
    jl dot1

    /* alpha = rr / pq   (kept in xmm8) */
    movsd S_RR(%rsp), %xmm8
    divsd %xmm0, %xmm8

    /* x += alpha*p ; r -= alpha*q */
    mov S_X(%rsp), %rdi
    mov S_P(%rsp), %rsi
    mov S_Q(%rsp), %rdx
    mov S_R(%rsp), %r8
    mov S_N(%rsp), %rcx
    xor %rax, %rax
upd:
    movsd (%rsi,%rax,8), %xmm2
    mulsd %xmm8, %xmm2
    addsd (%rdi,%rax,8), %xmm2
    movsd %xmm2, (%rdi,%rax,8)
    movsd (%rdx,%rax,8), %xmm3
    mulsd %xmm8, %xmm3
    movsd (%r8,%rax,8), %xmm4
    subsd %xmm3, %xmm4
    movsd %xmm4, (%r8,%rax,8)
    inc %rax
    cmp %rcx, %rax
    jl upd

    /* rr_new = dot(r, r) */
    mov S_R(%rsp), %rsi
    mov S_N(%rsp), %rcx
    xorpd %xmm0, %xmm0
    xor %rax, %rax
dot2:
    movsd (%rsi,%rax,8), %xmm1
    mulsd (%rsi,%rax,8), %xmm1
    addsd %xmm1, %xmm0
    inc %rax
    cmp %rcx, %rax
    jl dot2

    /* beta = rr_new / rr ; rr = rr_new */
    movsd S_RR(%rsp), %xmm1
    movapd %xmm0, %xmm2
    divsd %xmm1, %xmm2
    movsd %xmm0, S_RR(%rsp)

    /* p = r + beta*p */
    mov S_P(%rsp), %rdi
    mov S_R(%rsp), %rsi
    mov S_N(%rsp), %rcx
    xor %rax, %rax
pupd:
    movsd (%rdi,%rax,8), %xmm3
    mulsd %xmm2, %xmm3
    addsd (%rsi,%rax,8), %xmm3
    movsd %xmm3, (%rdi,%rax,8)
    inc %rax
    cmp %rcx, %rax
    jl pupd

    decq S_IT(%rsp)
    jnz iter

done:
    movsd S_RR(%rsp), %xmm0
    add $FRAME, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret

/* ------------------------------------------------------------------
 * apply(nx, ny, nz, S_APIN, S_APOUT): v = A u
 * Entered with jmp; returns with jmp *S_RET(%rsp).
 * Uses rbx = i, rbp = j, r12 = k, r13 = c, r11 = ny*nz,
 * r10 = nz, r9 = ny, r8 = nx, rsi = u, rdi = v.
 * ------------------------------------------------------------------ */
apply:
    mov S_NX(%rsp), %r8
    mov S_NY(%rsp), %r9
    mov S_NZ(%rsp), %r10
    mov %r9, %r11
    imul %r10, %r11
    mov S_APIN(%rsp), %rsi
    mov S_APOUT(%rsp), %rdi
    xor %rbx, %rbx
    xor %r13, %r13
ap_i:
    xor %rbp, %rbp
ap_j:
    xor %r12, %r12
ap_k:
    movsd (%rsi,%r13,8), %xmm0
    mulsd six(%rip), %xmm0

    /* if (i > 0) s -= u[c - ny*nz] */
    test %rbx, %rbx
    jz 1f
    mov %r13, %rax
    sub %r11, %rax
    subsd (%rsi,%rax,8), %xmm0
1:
    /* if (i < nx-1) s -= u[c + ny*nz] */
    lea 1(%rbx), %rax
    cmp %r8, %rax
    jge 2f
    mov %r13, %rax
    add %r11, %rax
    subsd (%rsi,%rax,8), %xmm0
2:
    /* if (j > 0) s -= u[c - nz] */
    test %rbp, %rbp
    jz 3f
    mov %r13, %rax
    sub %r10, %rax
    subsd (%rsi,%rax,8), %xmm0
3:
    /* if (j < ny-1) s -= u[c + nz] */
    lea 1(%rbp), %rax
    cmp %r9, %rax
    jge 4f
    mov %r13, %rax
    add %r10, %rax
    subsd (%rsi,%rax,8), %xmm0
4:
    /* if (k > 0) s -= u[c - 1] */
    test %r12, %r12
    jz 5f
    lea -1(%r13), %rax
    subsd (%rsi,%rax,8), %xmm0
5:
    /* if (k < nz-1) s -= u[c + 1] */
    lea 1(%r12), %rax
    cmp %r10, %rax
    jge 6f
    lea 1(%r13), %rax
    subsd (%rsi,%rax,8), %xmm0
6:
    movsd %xmm0, (%rdi,%r13,8)

    inc %r12
    inc %r13
    cmp %r10, %r12
    jl ap_k
    inc %rbp
    cmp %r9, %rbp
    jl ap_j
    inc %rbx
    cmp %r8, %rbx
    jl ap_i

    jmp *S_RET(%rsp)

    .size cg, .-cg

    .section .rodata
    .p2align 3
six:
    .double 6.0

    .section .note.GNU-stack,"",@progbits
