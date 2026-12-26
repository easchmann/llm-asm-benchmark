.globl cg

cg:
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    sub $56, %rsp
    
    mov %rdi, %r12          /* nx */
    mov %rsi, %r13          /* ny */
    mov %rdx, %r14          /* nz */
    mov %rcx, %r15          /* iters */
    mov %r8, %rbx           /* b */
    mov %r9, %r10           /* x */
    mov 32(%rbp), %r11      /* work */
    
    /* Calculate n = nx*ny*nz */
    mov %r12, %rax
    imul %r13, %rax
    imul %r14, %rax
    mov %rax, -8(%rbp)      /* n */
    
    /* Setup pointers into work array */
    mov %r11, %rcx          /* r = work */
    mov %rax, %rdx
    lea (%r11,%rdx,8), %rsi /* p = work + n*8 */
    lea (%rsi,%rdx,8), %rdi /* q = work + 2*n*8 */
    mov %rcx, -16(%rbp)     /* r pointer */
    mov %rsi, -24(%rbp)     /* p pointer */
    mov %rdi, -32(%rbp)     /* q pointer */
    
    /* Compute q = A(x) */
    mov %r10, %rax          /* input */
    mov %rdi, %rcx          /* output into q */
    call .Lapply
    
    /* r = b - q */
    mov -8(%rbp), %rdx      /* n */
    xor %rcx, %rcx
.L_r_init:
    cmp %rdx, %rcx
    jge .L_r_init_end
    movsd (%rbx,%rcx,8), %xmm0
    movsd (%rdi,%rcx,8), %xmm1
    subsd %xmm1, %xmm0
    movsd %xmm0, (%r11,%rcx,8)
    inc %rcx
    jmp .L_r_init
.L_r_init_end:
    
    /* p = r */
    mov -8(%rbp), %rdx
    xor %rcx, %rcx
.L_p_init:
    cmp %rdx, %rcx
    jge .L_p_init_end
    movsd (%r11,%rcx,8), %xmm0
    movsd %xmm0, (%rsi,%rcx,8)
    inc %rcx
    jmp .L_p_init
.L_p_init_end:
    
    /* rr = r.r */
    xorpd %xmm0, %xmm0
    mov -8(%rbp), %rdx
    xor %rcx, %rcx
.L_rr_init:
    cmp %rdx, %rcx
    jge .L_rr_init_end
    movsd (%r11,%rcx,8), %xmm1
    mulsd %xmm1, %xmm1
    addsd %xmm1, %xmm0
    inc %rcx
    jmp .L_rr_init
.L_rr_init_end:
    movsd %xmm0, -40(%rbp)  /* rr */
    
    /* Main iteration loop */
    test %r15, %r15
    jle .L_done
    
    xor %r8, %r8            /* iter counter */
.L_main_loop:
    cmp %r15, %r8
    jge .L_done
    
    /* q = A(p) */
    mov %rsi, %rax          /* input = p */
    mov %rdi, %rcx          /* output into q */
    call .Lapply
    
    /* Compute p.q */
    xorpd %xmm0, %xmm0
    mov -8(%rbp), %rdx
    xor %rcx, %rcx
.L_pq:
    cmp %rdx, %rcx
    jge .L_pq_end
    movsd (%rsi,%rcx,8), %xmm1
    mulsd (%rdi,%rcx,8), %xmm1
    addsd %xmm1, %xmm0
    inc %rcx
    jmp .L_pq
.L_pq_end:
    movsd %xmm0, -48(%rbp)  /* pq */
    
    /* alpha = rr / pq */
    movsd -40(%rbp), %xmm0
    divsd -48(%rbp), %xmm0
    movsd %xmm0, -56(%rbp)  /* alpha */
    
    /* x += alpha*p */
    mov -8(%rbp), %rdx
    xor %rcx, %rcx
.L_x_update:
    cmp %rdx, %rcx
    jge .L_x_update_end
    movsd (%r10,%rcx,8), %xmm0
    movsd (%rsi,%rcx,8), %xmm1
    mulsd -56(%rbp), %xmm1
    addsd %xmm1, %xmm0
    movsd %xmm0, (%r10,%rcx,8)
    inc %rcx
    jmp .L_x_update
.L_x_update_end:
    
    /* r -= alpha*q */
    mov -8(%rbp), %rdx
    xor %rcx, %rcx
.L_r_update:
    cmp %rdx, %rcx
    jge .L_r_update_end
    movsd (%r11,%rcx,8), %xmm0
    movsd (%rdi,%rcx,8), %xmm1
    mulsd -56(%rbp), %xmm1
    subsd %xmm1, %xmm0
    movsd %xmm0, (%r11,%rcx,8)
    inc %rcx
    jmp .L_r_update
.L_r_update_end:
    
    /* rr_new = r.r */
    xorpd %xmm0, %xmm0
    mov -8(%rbp), %rdx
    xor %rcx, %rcx
.L_rr_new:
    cmp %rdx, %rcx
    jge .L_rr_new_end
    movsd (%r11,%rcx,8), %xmm1
    mulsd %xmm1, %xmm1
    addsd %xmm1, %xmm0
    inc %rcx
    jmp .L_rr_new
.L_rr_new_end:
    
    /* beta = rr_new / rr */
    movsd %xmm0, -48(%rbp)  /* rr_new */
    divsd -40(%rbp), %xmm0
    movsd %xmm0, -56(%rbp)  /* beta */
    
    /* p = r + beta*p */
    mov -8(%rbp), %rdx
    xor %rcx, %rcx
.L_p_update:
    cmp %rdx, %rcx
    jge .L_p_update_end
    movsd (%r11,%rcx,8), %xmm0
    movsd (%rsi,%rcx,8), %xmm1
    mulsd -56(%rbp), %xmm1
    addsd %xmm1, %xmm0
    movsd %xmm0, (%rsi,%rcx,8)
    inc %rcx
    jmp .L_p_update
.L_p_update_end:
    
    /* rr = rr_new */
    movsd -48(%rbp), %xmm0
    movsd %xmm0, -40(%rbp)
    
    inc %r8
    jmp .L_main_loop
    
.L_done:
    movsd -40(%rbp), %xmm0
    add $56, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret

/* .Lapply: Compute output = A(input)
   rax = input array
   rcx = output array
   Clobbered: all except r12, r13, r14, r15
*/
.Lapply:
    push %rax
    push %rbx
    push %rcx
    push %rdx
    push %rsi
    push %rdi
    
    mov %rcx, %rdi          /* rdi = output */
    mov %rax, %rsi          /* rsi = input */
    mov -8(%rbp), %r8       /* r8 = n */
    
    xor %r9, %r9            /* r9 = index */
.La_loop:
    cmp %r8, %r9
    jge .La_exit
    
    /* Compute i, j, k from index */
    mov %r9, %rax
    mov %r13, %rbx
    imul %r14, %rbx
    
    xor %edx, %edx
    div %rbx
    mov %rax, %r10          /* r10 = i */
    mov %rdx, %rax          /* rax = j*nz+k */
    
    xor %edx, %edx
    mov %r14, %rcx
    div %rcx
    mov %rax, %rax          /* rax = j */
    mov %rdx, %rcx          /* rcx = k */
    
    /* Now: r10=i, rax=j, rcx=k */
    
    /* result = 6*input[index] */
    movsd (%rsi,%r9,8), %xmm0
    mulsd .LC6(%rip), %xmm0
    
    /* Subtract neighbor contributions */
    /* Compute neighbor offsets relative to (i,j,k) */
    
    /* i-1 neighbor */
    cmp $0, %r10
    jle .La_no_im1
    mov %r13, %rbx
    imul %r14, %rbx
    mov %r9, %rdx
    sub %rbx, %rdx
    movsd (%rsi,%rdx,8), %xmm1
    subsd %xmm1, %xmm0
.La_no_im1:
    
    /* i+1 neighbor */
    mov %r10, %rbx
    inc %rbx
    cmp %r12, %rbx
    jge .La_no_ip1
    mov %r13, %rbx
    imul %r14, %rbx
    mov %r9, %rdx
    add %rbx, %rdx
    movsd (%rsi,%rdx,8), %xmm1
    subsd %xmm1, %xmm0
.La_no_ip1:
    
    /* j-1 neighbor */
    test %rax, %rax
    jz .La_no_jm1
    mov %r9, %rdx
    sub %r14, %rdx
    movsd (%rsi,%rdx,8), %xmm1
    subsd %xmm1, %xmm0
.La_no_jm1:
    
    /* j+1 neighbor */
    mov %rax, %rbx
    inc %rbx
    cmp %r13, %rbx
    jge .La_no_jp1
    mov %r9, %rdx
    add %r14, %rdx
    cmp %r8, %rdx
    jge .La_no_jp1
    movsd (%rsi,%rdx,8), %xmm1
    subsd %xmm1, %xmm0
.La_no_jp1:
    
    /* k-1 neighbor */
    test %rcx, %rcx
    jz .La_no_km1
    mov %r9, %rdx
    dec %rdx
    movsd (%rsi,%rdx,8), %xmm1
    subsd %xmm1, %xmm0
.La_no_km1:
    
    /* k+1 neighbor */
    mov %rcx, %rbx
    inc %rbx
    cmp %r14, %rbx
    jge .La_no_kp1
    mov %r9, %rdx
    inc %rdx
    movsd (%rsi,%rdx,8), %xmm1
    subsd %xmm1, %xmm0
.La_no_kp1:
    
    /* Store result */
    movsd %xmm0, (%rdi,%r9,8)
    
    inc %r9
    jmp .La_loop
    
.La_exit:
    pop %rdi
    pop %rsi
    pop %rdx
    pop %rcx
    pop %rbx
    pop %rax
    ret

.section .rodata
.align 8
.LC6: .double 6.0
