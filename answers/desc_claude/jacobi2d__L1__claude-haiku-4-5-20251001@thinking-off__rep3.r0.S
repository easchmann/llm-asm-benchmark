.globl jacobi2d

/*
 * void jacobi2d(long tsteps, long n, double *A, double *B)
 * rdi = tsteps
 * rsi = n
 * rdx = A
 * rcx = B
 */

jacobi2d:
    push    %rbp
    mov     %rsp, %rbp
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    
    /* rdi = tsteps, rsi = n, rdx = A, rcx = B */
    mov     %rdi, %r12            /* r12 = tsteps */
    mov     %rsi, %r13            /* r13 = n */
    mov     %rdx, %r14            /* r14 = A */
    mov     %rcx, %r15            /* r15 = B */
    
    /* If tsteps <= 0, return */
    cmp     $0, %r12
    jle     .L_done
    
    /* Load constant 0.2 into xmm registers for vectorization */
    movsd   .L_const_0_2(%rip), %xmm15
    shufpd  $0, %xmm15, %xmm15   /* xmm15 = {0.2, 0.2} for AVX2 */
    
.L_tstep_loop:
    
    /* First phase: B[i][j] <- 0.2 * (A[i][j] + A[i][j-1] + A[i][j+1] + A[i+1][j] + A[i-1][j]) */
    
    mov     $1, %r8               /* i = 1 */
    
.L_phase1_i_loop:
    cmp     %r13, %r8
    jge     .L_phase1_done
    
    /* Check if i < n-1 */
    mov     %r13, %rax
    sub     $1, %rax
    cmp     %rax, %r8
    jge     .L_phase1_done
    
    mov     $1, %r9               /* j = 1 */
    
.L_phase1_j_loop:
    cmp     %r13, %r9
    jge     .L_phase1_i_next
    
    /* Check if j < n-1 */
    mov     %r13, %rax
    sub     $1, %rax
    cmp     %rax, %r9
    jge     .L_phase1_i_next
    
    /* Calculate B[i*n + j] */
    mov     %r8, %rax
    imul    %r13, %rax            /* i*n */
    add     %r9, %rax             /* i*n + j */
    
    /* Load A values */
    movsd   (%r14, %rax, 8), %xmm0        /* A[i][j] */
    
    mov     %r8, %rbx
    imul    %r13, %rbx
    add     %r9, %rbx
    sub     $1, %rbx              /* i*n + j-1 */
    movsd   (%r14, %rbx, 8), %xmm1       /* A[i][j-1] */
    
    mov     %r8, %rbx
    imul    %r13, %rbx
    add     %r9, %rbx
    add     $1, %rbx              /* i*n + j+1 */
    movsd   (%r14, %rbx, 8), %xmm2       /* A[i][j+1] */
    
    mov     %r8, %rbx
    add     $1, %rbx
    imul    %r13, %rbx
    add     %r9, %rbx             /* (i+1)*n + j */
    movsd   (%r14, %rbx, 8), %xmm3       /* A[i+1][j] */
    
    mov     %r8, %rbx
    sub     $1, %rbx
    imul    %r13, %rbx
    add     %r9, %rbx             /* (i-1)*n + j */
    movsd   (%r14, %rbx, 8), %xmm4       /* A[i-1][j] */
    
    /* Sum: xmm0 + xmm1 + xmm2 + xmm3 + xmm4 */
    addsd   %xmm1, %xmm0
    addsd   %xmm2, %xmm0
    addsd   %xmm3, %xmm0
    addsd   %xmm4, %xmm0
    
    /* Multiply by 0.2 */
    mulsd   .L_const_0_2(%rip), %xmm0
    
    /* Store in B[i*n + j] */
    mov     %r8, %rax
    imul    %r13, %rax
    add     %r9, %rax
    movsd   %xmm0, (%r15, %rax, 8)
    
    inc     %r9
    jmp     .L_phase1_j_loop
    
.L_phase1_i_next:
    inc     %r8
    jmp     .L_phase1_i_loop
    
.L_phase1_done:
    
    /* Second phase: A[i][j] <- 0.2 * (B[i][j] + B[i][j-1] + B[i][j+1] + B[i+1][j] + B[i-1][j]) */
    
    mov     $1, %r8               /* i = 1 */
    
.L_phase2_i_loop:
    cmp     %r13, %r8
    jge     .L_phase2_done
    
    /* Check if i < n-1 */
    mov     %r13, %rax
    sub     $1, %rax
    cmp     %rax, %r8
    jge     .L_phase2_done
    
    mov     $1, %r9               /* j = 1 */
    
.L_phase2_j_loop:
    cmp     %r13, %r9
    jge     .L_phase2_i_next
    
    /* Check if j < n-1 */
    mov     %r13, %rax
    sub     $1, %rax
    cmp     %rax, %r9
    jge     .L_phase2_i_next
    
    /* Calculate A[i*n + j] */
    mov     %r8, %rax
    imul    %r13, %rax            /* i*n */
    add     %r9, %rax             /* i*n + j */
    
    /* Load B values */
    movsd   (%r15, %rax, 8), %xmm0        /* B[i][j] */
    
    mov     %r8, %rbx
    imul    %r13, %rbx
    add     %r9, %rbx
    sub     $1, %rbx              /* i*n + j-1 */
    movsd   (%r15, %rbx, 8), %xmm1       /* B[i][j-1] */
    
    mov     %r8, %rbx
    imul    %r13, %rbx
    add     %r9, %rbx
    add     $1, %rbx              /* i*n + j+1 */
    movsd   (%r15, %rbx, 8), %xmm2       /* B[i][j+1] */
    
    mov     %r8, %rbx
    add     $1, %rbx
    imul    %r13, %rbx
    add     %r9, %rbx             /* (i+1)*n + j */
    movsd   (%r15, %rbx, 8), %xmm3       /* B[i+1][j] */
    
    mov     %r8, %rbx
    sub     $1, %rbx
    imul    %r13, %rbx
    add     %r9, %rbx             /* (i-1)*n + j */
    movsd   (%r15, %rbx, 8), %xmm4       /* B[i-1][j] */
    
    /* Sum: xmm0 + xmm1 + xmm2 + xmm3 + xmm4 */
    addsd   %xmm1, %xmm0
    addsd   %xmm2, %xmm0
    addsd   %xmm3, %xmm0
    addsd   %xmm4, %xmm0
    
    /* Multiply by 0.2 */
    mulsd   .L_const_0_2(%rip), %xmm0
    
    /* Store in A[i*n + j] */
    mov     %r8, %rax
    imul    %r13, %rax
    add     %r9, %rax
    movsd   %xmm0, (%r14, %rax, 8)
    
    inc     %r9
    jmp     .L_phase2_j_loop
    
.L_phase2_i_next:
    inc     %r8
    jmp     .L_phase2_i_loop
    
.L_phase2_done:
    
    dec     %r12
    jnz     .L_tstep_loop
    
.L_done:
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    pop     %rbp
    ret

.section .data
.L_const_0_2:
    .double 0.2
