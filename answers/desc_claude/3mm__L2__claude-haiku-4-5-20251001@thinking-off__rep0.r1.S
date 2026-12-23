.globl mm3
.text

/* mm3(long ni, long nj, long nk, long nl, long nm, double *E, const double *A, const double *B, double *F, const double *C, const double *D, double *G)
   rdi: ni
   rsi: nj
   rdx: nk
   rcx: nl
   r8:  nm
   r9:  E
   [rsp+8]: A
   [rsp+16]: B
   [rsp+24]: F
   [rsp+32]: C
   [rsp+40]: D
   [rsp+48]: G
*/

mm3:
    push %rbp
    mov %rsp, %rbp
    sub $64, %rsp            /* Allocate space for local variables */
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    
    /* Save arguments in local variables */
    mov %rdi, -8(%rbp)       /* ni */
    mov %rsi, -16(%rbp)      /* nj */
    mov %rdx, -24(%rbp)      /* nk */
    mov %rcx, -32(%rbp)      /* nl */
    mov %r8, -40(%rbp)       /* nm */
    mov %r9, -48(%rbp)       /* E */
    mov 16(%rbp), %r12       /* A */
    mov 24(%rbp), %r13       /* B */
    mov 32(%rbp), %r14       /* F */
    mov 40(%rbp), %r15       /* C */
    mov 48(%rbp), %rbx       /* D */
    mov 56(%rbp), %r10       /* G */
    mov %r10, -56(%rbp)      /* G */
    
    /* Compute E = A * B (ni x nj) */
    xor %r11, %r11           /* i = 0 */
.loop_E_i:
    cmp -8(%rbp), %r11
    jge .end_E
    
    xor %r8, %r8             /* j = 0 */
.loop_E_j:
    cmp -16(%rbp), %r8
    jge .next_E_i
    
    xorpd %xmm0, %xmm0       /* accumulator */
    xor %rcx, %rcx           /* k = 0 */
.loop_E_k:
    cmp -24(%rbp), %rcx
    jge .store_E
    
    mov %r11, %rax
    imul -24(%rbp), %rax
    add %rcx, %rax
    movsd (%r12,%rax,8), %xmm1  /* A[i*nk + k] */
    
    mov %rcx, %rax
    imul -16(%rbp), %rax
    add %r8, %rax
    movsd (%r13,%rax,8), %xmm2  /* B[k*nj + j] */
    
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    
    inc %rcx
    jmp .loop_E_k
    
.store_E:
    mov %r11, %rax
    imul -16(%rbp), %rax
    add %r8, %rax
    mov -48(%rbp), %r9
    movsd %xmm0, (%r9,%rax,8)  /* E[i*nj + j] */
    
    inc %r8
    jmp .loop_E_j
    
.next_E_i:
    inc %r11
    jmp .loop_E_i
    
.end_E:
    /* Compute F = C * D (nj x nl) */
    xor %r11, %r11           /* i = 0 */
.loop_F_i:
    cmp -16(%rbp), %r11
    jge .end_F
    
    xor %r8, %r8             /* j = 0 */
.loop_F_j:
    cmp -32(%rbp), %r8
    jge .next_F_i
    
    xorpd %xmm0, %xmm0       /* accumulator */
    xor %rcx, %rcx           /* k = 0 */
.loop_F_k:
    cmp -40(%rbp), %rcx
    jge .store_F
    
    mov %r11, %rax
    imul -40(%rbp), %rax
    add %rcx, %rax
    movsd (%r15,%rax,8), %xmm1  /* C[i*nm + k] */
    
    mov %rcx, %rax
    imul -32(%rbp), %rax
    add %r8, %rax
    movsd (%rbx,%rax,8), %xmm2  /* D[k*nl + j] */
    
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    
    inc %rcx
    jmp .loop_F_k
    
.store_F:
    mov %r11, %rax
    imul -32(%rbp), %rax
    add %r8, %rax
    movsd %xmm0, (%r14,%rax,8)  /* F[i*nl + j] */
    
    inc %r8
    jmp .loop_F_j
    
.next_F_i:
    inc %r11
    jmp .loop_F_i
    
.end_F:
    /* Compute G = E * F (ni x nl) */
    xor %r11, %r11           /* i = 0 */
.loop_G_i:
    cmp -8(%rbp), %r11
    jge .end_G
    
    xor %r8, %r8             /* j = 0 */
.loop_G_j:
    cmp -32(%rbp), %r8
    jge .next_G_i
    
    xorpd %xmm0, %xmm0       /* accumulator */
    xor %rcx, %rcx           /* k = 0 */
.loop_G_k:
    cmp -16(%rbp), %rcx
    jge .store_G
    
    mov %r11, %rax
    imul -16(%rbp), %rax
    add %rcx, %rax
    mov -48(%rbp), %r9
    movsd (%r9,%rax,8), %xmm1  /* E[i*nj + k] */
    
    mov %rcx, %rax
    imul -32(%rbp), %rax
    add %r8, %rax
    movsd (%r14,%rax,8), %xmm2  /* F[k*nl + j] */
    
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    
    inc %rcx
    jmp .loop_G_k
    
.store_G:
    mov %r11, %rax
    imul -32(%rbp), %rax
    add %r8, %rax
    mov -56(%rbp), %r10
    movsd %xmm0, (%r10,%rax,8)  /* G[i*nl + j] */
    
    inc %r8
    jmp .loop_G_j
    
.next_G_i:
    inc %r11
    jmp .loop_G_i
    
.end_G:
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    add $64, %rsp
    pop %rbp
    ret
