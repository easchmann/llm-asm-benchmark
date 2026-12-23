/* bicg - Compute s = A^T r and q = A p
 * rdi = m, rsi = n, rdx = A, rcx = s, r8 = q, r9 = p, rsp+8 = r
 */
.globl bicg
.section .text

bicg:
    /* Save callee-saved registers */
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    
    /* At this point, rsp is 16-byte aligned (5 pushes of 8 bytes = 40 bytes, plus the call = 48 bytes) */
    /* Actually: entry rsp is misaligned by 8. After 5 pushes (40 bytes), rsp is aligned. */
    /* The 7th argument (r) is at rsp + 40 (5 pushes * 8) */
    
    /* Arguments:
     * rdi = m
     * rsi = n
     * rdx = A (pointer)
     * rcx = s (pointer)
     * r8 = q (pointer)
     * r9 = p (pointer)
     * 40(%rsp) = r (pointer) after 5 pushes
     */
    
    mov 40(%rsp), %r10   /* r10 = r pointer */
    
    /* m = rdi, n = rsi, A = rdx, s = rcx, q = r8, p = r9, r = r10 */
    
    mov %rdi, %r12       /* r12 = m */
    mov %rsi, %r13       /* r13 = n */
    mov %rdx, %r14       /* r14 = A */
    mov %r9, %r15        /* r15 = p */
    
    /* Compute q = A p first (q has n elements) */
    /* q[i] = sum over j of A[i*m + j] * p[j] */
    
    xor %rax, %rax       /* i = 0 */
    
.loop_q:
    cmp %r13, %rax
    jge .end_q
    
    /* Compute q[i] */
    xorpd %xmm0, %xmm0   /* accumulator = 0 */
    xor %rbx, %rbx       /* j = 0 */
    
.loop_q_inner:
    cmp %r12, %rbx
    jge .end_q_inner
    
    /* A[i*m + j] is at A + (i*m + j)*8 */
    mov %rax, %r11
    imul %r12, %r11      /* r11 = i*m */
    add %rbx, %r11       /* r11 = i*m + j */
    movsd (%r14, %r11, 8), %xmm1   /* xmm1 = A[i*m + j] */
    movsd (%r15, %rbx, 8), %xmm2   /* xmm2 = p[j] */
    mulsd %xmm2, %xmm1              /* xmm1 = A[i*m + j] * p[j] */
    addsd %xmm1, %xmm0              /* accumulate */
    
    inc %rbx
    jmp .loop_q_inner
    
.end_q_inner:
    /* Store q[i] */
    movsd %xmm0, (%r8, %rax, 8)
    inc %rax
    jmp .loop_q
    
.end_q:
    /* Compute s = A^T r (s has m elements) */
    /* s[j] = sum over i of A[i*m + j] * r[i] */
    
    xor %rbx, %rbx       /* j = 0 */
    
.loop_s:
    cmp %r12, %rbx
    jge .end_s
    
    /* Compute s[j] */
    xorpd %xmm0, %xmm0   /* accumulator = 0 */
    xor %rax, %rax       /* i = 0 */
    
.loop_s_inner:
    cmp %r13, %rax
    jge .end_s_inner
    
    /* A[i*m + j] is at A + (i*m + j)*8 */
    mov %rax, %r11
    imul %r12, %r11      /* r11 = i*m */
    add %rbx, %r11       /* r11 = i*m + j */
    movsd (%r14, %r11, 8), %xmm1   /* xmm1 = A[i*m + j] */
    movsd (%r10, %rax, 8), %xmm2   /* xmm2 = r[i] */
    mulsd %xmm2, %xmm1              /* xmm1 = A[i*m + j] * r[i] */
    addsd %xmm1, %xmm0              /* accumulate */
    
    inc %rax
    jmp .loop_s_inner
    
.end_s_inner:
    /* Store s[j] */
    movsd %xmm0, (%rcx, %rbx, 8)
    inc %rbx
    jmp .loop_s
    
.end_s:
    /* Restore registers and return */
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    ret
