.text
.globl mm3
.type mm3, @function
mm3:
    push %rbp
    mov %rsp, %rbp
    sub $96, %rsp

    mov %rdi, -8(%rbp)      /* ni */
    mov %rsi, -16(%rbp)     /* nj */
    mov %rdx, -24(%rbp)     /* nk */
    mov %rcx, -32(%rbp)     /* nl */
    mov %r8,  -40(%rbp)     /* nm */
    mov %r9,  -48(%rbp)     /* E  */

    mov 16(%rbp), %rax
    mov %rax, -56(%rbp)     /* A */
    mov 24(%rbp), %rax
    mov %rax, -64(%rbp)     /* B */
    mov 32(%rbp), %rax
    mov %rax, -72(%rbp)     /* F */
    mov 40(%rbp), %rax
    mov %rax, -80(%rbp)     /* C */
    mov 48(%rbp), %rax
    mov %rax, -88(%rbp)     /* D */
    mov 56(%rbp), %rax
    mov %rax, -96(%rbp)     /* G */

    /* ---- Loop 1: E = A * B  (ni x nj x nk) ---- */
    mov $0, %r10
.L1_i:
    mov -8(%rbp), %rax
    cmp %rax, %r10
    jge .L1_i_end
    mov $0, %r11
.L1_j:
    mov -16(%rbp), %rax
    cmp %rax, %r11
    jge .L1_j_end
    xorpd %xmm0, %xmm0
    mov $0, %r8
.L1_k:
    mov -24(%rbp), %rax
    cmp %rax, %r8
    jge .L1_k_end
    mov %r10, %rax
    imul -24(%rbp), %rax
    add %r8, %rax
    mov -56(%rbp), %rdx
    lea (%rdx,%rax,8), %rax
    movsd (%rax), %xmm1
    mov %r8, %rax
    imul -16(%rbp), %rax
    add %r11, %rax
    mov -64(%rbp), %rdx
    lea (%rdx,%rax,8), %rax
    movsd (%rax), %xmm2
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    inc %r8
    jmp .L1_k
.L1_k_end:
    mov %r10, %rax
    imul -16(%rbp), %rax
    add %r11, %rax
    mov -48(%rbp), %rdx
    lea (%rdx,%rax,8), %rax
    movsd %xmm0, (%rax)
    inc %r11
    jmp .L1_j
.L1_j_end:
    inc %r10
    jmp .L1_i
.L1_i_end:

    /* ---- Loop 2: F = C * D  (nj x nl x nm) ---- */
    mov $0, %r10
.L2_i:
    mov -16(%rbp), %rax
    cmp %rax, %r10
    jge .L2_i_end
    mov $0, %r11
.L2_j:
    mov -32(%rbp), %rax
    cmp %rax, %r11
    jge .L2_j_end
    xorpd %xmm0, %xmm0
    mov $0, %r8
.L2_k:
    mov -40(%rbp), %rax
    cmp %rax, %r8
    jge .L2_k_end
    mov %r10, %rax
    imul -40(%rbp), %rax
    add %r8, %rax
    mov -80(%rbp), %rdx
    lea (%rdx,%rax,8), %rax
    movsd (%rax), %xmm1
    mov %r8, %rax
    imul -32(%rbp), %rax
    add %r11, %rax
    mov -88(%rbp), %rdx
    lea (%rdx,%rax,8), %rax
    movsd (%rax), %xmm2
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    inc %r8
    jmp .L2_k
.L2_k_end:
    mov %r10, %rax
    imul -32(%rbp), %rax
    add %r11, %rax
    mov -72(%rbp), %rdx
    lea (%rdx,%rax,8), %rax
    movsd %xmm0, (%rax)
    inc %r11
    jmp .L2_j
.L2_j_end:
    inc %r10
    jmp .L2_i
.L2_i_end:

    /* ---- Loop 3: G = E * F  (ni x nl x nj) ---- */
    mov $0, %r10
.L3_i:
    mov -8(%rbp), %rax
    cmp %rax, %r10
    jge .L3_i_end
    mov $0, %r11
.L3_j:
    mov -32(%rbp), %rax
    cmp %rax, %r11
    jge .L3_j_end
    xorpd %xmm0, %xmm0
    mov $0, %r8
.L3_k:
    mov -16(%rbp), %rax
    cmp %rax, %r8
    jge .L3_k_end
    mov %r10, %rax
    imul -16(%rbp), %rax
    add %r8, %rax
    mov -48(%rbp), %rdx
    lea (%rdx,%rax,8), %rax
    movsd (%rax), %xmm1
    mov %r8, %rax
    imul -32(%rbp), %rax
    add %r11, %rax
    mov -72(%rbp), %rdx
    lea (%rdx,%rax,8), %rax
    movsd (%rax), %xmm2
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    inc %r8
    jmp .L3_k
.L3_k_end:
    mov %r10, %rax
    imul -32(%rbp), %rax
    add %r11, %rax
    mov -96(%rbp), %rdx
    lea (%rdx,%rax,8), %rax
    movsd %xmm0, (%rax)
    inc %r11
    jmp .L3_j
.L3_j_end:
    inc %r10
    jmp .L3_i
.L3_i_end:

    add $96, %rsp
    pop %rbp
    ret
.size mm3, .-mm3
