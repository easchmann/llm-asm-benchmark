/* x86-64 AT&T syntax, SysV ABI
 * void mm3(long ni, long nj, long nk, long nl, long nm,
 *          double *E, const double *A, const double *B,
 *          double *F, const double *C, const double *D,
 *          double *G)
 *
 * Computes G = (A*B) * (C*D) using E and F as scratch.
 *
 * Incoming args:
 *   rdi = ni, rsi = nj, rdx = nk, rcx = nl, r8 = nm, r9 = E
 *   [rsp+8]  = A
 *   [rsp+16] = B
 *   [rsp+24] = F
 *   [rsp+32] = C
 *   [rsp+40] = D
 *   [rsp+48] = G
 */

    .globl mm3
    .text
mm3:
    push %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    sub $96, %rsp

    /* save register args into local frame */
    movq %rdi, 0(%rsp)    /* ni */
    movq %rsi, 8(%rsp)    /* nj */
    movq %rdx, 16(%rsp)   /* nk */
    movq %rcx, 24(%rsp)   /* nl */
    movq %r8,  32(%rsp)   /* nm */
    movq %r9,  40(%rsp)   /* E  */

    /* stack args: total displacement from entry rsp is 48 (pushes) + 96 (sub) = 144 */
    movq 152(%rsp), %rax
    movq %rax, 48(%rsp)   /* A */
    movq 160(%rsp), %rax
    movq %rax, 56(%rsp)   /* B */
    movq 168(%rsp), %rax
    movq %rax, 64(%rsp)   /* F */
    movq 176(%rsp), %rax
    movq %rax, 72(%rsp)   /* C */
    movq 184(%rsp), %rax
    movq %rax, 80(%rsp)   /* D */
    movq 192(%rsp), %rax
    movq %rax, 88(%rsp)   /* G */

    /* ================= Stage 1: E = A (ni x nk) * B (nk x nj) ================= */
    mov 0(%rsp), %r8      /* P = ni */
    mov 16(%rsp), %r9     /* Q = nk */
    mov 8(%rsp), %r10     /* R = nj */
    mov 48(%rsp), %r11    /* X = A */
    mov 56(%rsp), %r12    /* Y = B */
    mov 40(%rsp), %r13    /* Dst = E */
    xor %r14, %r14
s1_outer:
    cmp %r8, %r14
    jge s1_outer_done
    xor %r15, %r15
    mov %r14, %rbx
    imul %r9, %rbx
s1_inner:
    cmp %r10, %r15
    jge s1_inner_done
    pxor %xmm0, %xmm0
    xor %rax, %rax
s1_k:
    cmp %r9, %rax
    jge s1_k_done
    mov %rbx, %rcx
    add %rax, %rcx
    movsd (%r11,%rcx,8), %xmm1
    mov %rax, %rdx
    imul %r10, %rdx
    add %r15, %rdx
    movsd (%r12,%rdx,8), %xmm2
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    inc %rax
    jmp s1_k
s1_k_done:
    mov %r14, %rdx
    imul %r10, %rdx
    add %r15, %rdx
    movsd %xmm0, (%r13,%rdx,8)
    inc %r15
    jmp s1_inner
s1_inner_done:
    inc %r14
    jmp s1_outer
s1_outer_done:

    /* ================= Stage 2: F = C (nj x nm) * D (nm x nl) ================= */
    mov 8(%rsp), %r8      /* P = nj */
    mov 32(%rsp), %r9     /* Q = nm */
    mov 24(%rsp), %r10    /* R = nl */
    mov 72(%rsp), %r11    /* X = C */
    mov 80(%rsp), %r12    /* Y = D */
    mov 64(%rsp), %r13    /* Dst = F */
    xor %r14, %r14
s2_outer:
    cmp %r8, %r14
    jge s2_outer_done
    xor %r15, %r15
    mov %r14, %rbx
    imul %r9, %rbx
s2_inner:
    cmp %r10, %r15
    jge s2_inner_done
    pxor %xmm0, %xmm0
    xor %rax, %rax
s2_k:
    cmp %r9, %rax
    jge s2_k_done
    mov %rbx, %rcx
    add %rax, %rcx
    movsd (%r11,%rcx,8), %xmm1
    mov %rax, %rdx
    imul %r10, %rdx
    add %r15, %rdx
    movsd (%r12,%rdx,8), %xmm2
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    inc %rax
    jmp s2_k
s2_k_done:
    mov %r14, %rdx
    imul %r10, %rdx
    add %r15, %rdx
    movsd %xmm0, (%r13,%rdx,8)
    inc %r15
    jmp s2_inner
s2_inner_done:
    inc %r14
    jmp s2_outer
s2_outer_done:

    /* ================= Stage 3: G = E (ni x nj) * F (nj x nl) ================= */
    mov 0(%rsp), %r8      /* P = ni */
    mov 8(%rsp), %r9      /* Q = nj */
    mov 24(%rsp), %r10    /* R = nl */
    mov 40(%rsp), %r11    /* X = E */
    mov 64(%rsp), %r12    /* Y = F */
    mov 88(%rsp), %r13    /* Dst = G */
    xor %r14, %r14
s3_outer:
    cmp %r8, %r14
    jge s3_outer_done
    xor %r15, %r15
    mov %r14, %rbx
    imul %r9, %rbx
s3_inner:
    cmp %r10, %r15
    jge s3_inner_done
    pxor %xmm0, %xmm0
    xor %rax, %rax
s3_k:
    cmp %r9, %rax
    jge s3_k_done
    mov %rbx, %rcx
    add %rax, %rcx
    movsd (%r11,%rcx,8), %xmm1
    mov %rax, %rdx
    imul %r10, %rdx
    add %r15, %rdx
    movsd (%r12,%rdx,8), %xmm2
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    inc %rax
    jmp s3_k
s3_k_done:
    mov %r14, %rdx
    imul %r10, %rdx
    add %r15, %rdx
    movsd %xmm0, (%r13,%rdx,8)
    inc %r15
    jmp s3_inner
s3_inner_done:
    inc %r14
    jmp s3_outer
s3_outer_done:

    add $96, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret
