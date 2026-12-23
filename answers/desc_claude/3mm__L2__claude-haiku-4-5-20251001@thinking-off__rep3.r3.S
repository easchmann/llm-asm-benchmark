.globl mm3
.type mm3, @function

mm3:
    /* Read all arguments first (before any pushes)
     * rdi=ni, rsi=nj, rdx=nk, rcx=nl, r8=nm, r9=E
     * Stack: 8(%rsp)=A, 16(%rsp)=B, 24(%rsp)=F, 32(%rsp)=C, 40(%rsp)=D, 48(%rsp)=G
     */
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    sub $48, %rsp          /* Space to save pointers */
    
    /* Save all pointers and dimensions */
    mov %rdi, %r12        /* r12 = ni */
    mov %rsi, %r13        /* r13 = nj */
    mov %rdx, %r14        /* r14 = nk */
    mov %rcx, %r15        /* r15 = nl */
    mov %r8, %rbx         /* rbx = nm */
    mov %r9, (%rsp)       /* [rsp] = E */
    mov 88(%rsp), %rax    /* A (8+40 from stack after 5 pushes and sub 48) */
    mov %rax, 8(%rsp)     /* [rsp+8] = A */
    mov 96(%rsp), %rax    /* B */
    mov %rax, 16(%rsp)    /* [rsp+16] = B */
    mov 104(%rsp), %rax   /* F */
    mov %rax, 24(%rsp)    /* [rsp+24] = F */
    mov 112(%rsp), %rax   /* C */
    mov %rax, 32(%rsp)    /* [rsp+32] = C */
    mov 120(%rsp), %rax   /* D */
    mov %rax, 40(%rsp)    /* [rsp+40] = D */
    mov 128(%rsp), %rax   /* G */
    mov %rax, 48(%rsp)    /* [rsp+48] = G */
    
    /* Step 1: E = A * B */
    mov (%rsp), %r8       /* E */
    mov 8(%rsp), %r9      /* A */
    mov 16(%rsp), %r10    /* B */
    xor %rcx, %rcx        /* i */
.L1_i:
    cmp %r12, %rcx
    jge .L1_done
    xor %rdx, %rdx        /* j */
.L1_j:
    cmp %r13, %rdx
    jge .L1_i_next
    xorpd %xmm0, %xmm0   /* sum */
    xor %rax, %rax        /* k */
.L1_k:
    cmp %r14, %rax
    jge .L1_store
    mov %rcx, %r11
    imul %r14, %r11
    add %rax, %r11
    movsd (%r9,%r11,8), %xmm1
    mov %rax, %r11
    imul %r13, %r11
    add %rdx, %r11
    movsd (%r10,%r11,8), %xmm2
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    inc %rax
    jmp .L1_k
.L1_store:
    mov %rcx, %r11
    imul %r13, %r11
    add %rdx, %r11
    movsd %xmm0, (%r8,%r11,8)
    inc %rdx
    jmp .L1_j
.L1_i_next:
    inc %rcx
    jmp .L1_i
.L1_done:
    
    /* Step 2: F = C * D */
    mov 24(%rsp), %r8     /* F */
    mov 32(%rsp), %r9     /* C */
    mov 40(%rsp), %r10    /* D */
    xor %rcx, %rcx        /* i */
.L2_i:
    cmp %r13, %rcx
    jge .L2_done
    xor %rdx, %rdx        /* j */
.L2_j:
    cmp %r15, %rdx
    jge .L2_i_next
    xorpd %xmm0, %xmm0   /* sum */
    xor %rax, %rax        /* k */
.L2_k:
    cmp %rbx, %rax
    jge .L2_store
    mov %rcx, %r11
    imul %rbx, %r11
    add %rax, %r11
    movsd (%r9,%r11,8), %xmm1
    mov %rax, %r11
    imul %r15, %r11
    add %rdx, %r11
    movsd (%r10,%r11,8), %xmm2
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    inc %rax
    jmp .L2_k
.L2_store:
    mov %rcx, %r11
    imul %r15, %r11
    add %rdx, %r11
    movsd %xmm0, (%r8,%r11,8)
    inc %rdx
    jmp .L2_j
.L2_i_next:
    inc %rcx
    jmp .L2_i
.L2_done:
    
    /* Step 3: G = E * F */
    mov (%rsp), %r8       /* E */
    mov 24(%rsp), %r9     /* F */
    mov 48(%rsp), %r10    /* G */
    xor %rcx, %rcx        /* i */
.L3_i:
    cmp %r12, %rcx
    jge .L3_done
    xor %rdx, %rdx        /* j */
.L3_j:
    cmp %r15, %rdx
    jge .L3_i_next
    xorpd %xmm0, %xmm0   /* sum */
    xor %rax, %rax        /* k */
.L3_k:
    cmp %r13, %rax
    jge .L3_store
    mov %rcx, %r11
    imul %r13, %r11
    add %rax, %r11
    movsd (%r8,%r11,8), %xmm1
    mov %rax, %r11
    imul %r15, %r11
    add %rdx, %r11
    movsd (%r9,%r11,8), %xmm2
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    inc %rax
    jmp .L3_k
.L3_store:
    mov %rcx, %r11
    imul %r15, %r11
    add %rdx, %r11
    movsd %xmm0, (%r10,%r11,8)
    inc %rdx
    jmp .L3_j
.L3_i_next:
    inc %rcx
    jmp .L3_i
.L3_done:
    
    add $48, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    ret
