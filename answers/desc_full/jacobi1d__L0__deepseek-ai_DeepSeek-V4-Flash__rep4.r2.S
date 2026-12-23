    .text
    .globl jacobi1d
    .type jacobi1d, @function
/*
   Arguments:
   rdi = tsteps
   rsi = n
   rdx = A
   rcx = B
*/
jacobi1d:
    push    %rbp
    mov     %rsp, %rbp
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    /* If n <= 2, do nothing */
    mov     $3, %rax
    cmp     %rsi, %rax
    jg      .done

    /* Set up loop limits */
    lea     -2(%rsi), %r12          /* r12 = n-2 (last index to write) */
    mov     %rdi, %r13              /* r13 = tsteps */
    mov     %rdx, %r14              /* r14 = A */
    mov     %rcx, %r15              /* r15 = B */

    /* Main time loop */
    xor     %r8, %r8                /* t = 0 */
.time_loop:
    cmp     %r13, %r8
    jge     .done

    /* First pass: B[i] = (A[i-1] + A[i] + A[i+1]) / 3.0 */
    mov     $1, %rax                /* i = 1 */
    /* Number of elements to process = n-2 (indices 1 to n-2) */
    mov     %r12, %rcx              /* rcx = n-2 */
    sub     $1, %rcx                /* rcx = n-3 (number of elements after i=1) */
    
    /* Process i=1 separately for vector alignment simplicity */
    movsd   -8(%r14,%rax,8), %xmm0  /* A[0] */
    addsd   (%r14,%rax,8), %xmm0    /* A[1] */
    addsd   8(%r14,%rax,8), %xmm0   /* A[2] */
    divsd   .three(%rip), %xmm0
    movsd   %xmm0, (%r15,%rax,8)    /* B[1] */
    inc     %rax                    /* i = 2 */

    /* Vectorized main loop for remaining elements */
    mov     %rcx, %rdx
    sub     $1, %rdx                /* adjust for i=2 start */
    lea     1(%r14,%rax,8), %r9     /* pointer to A[i-1] */
    lea     1(%r15,%rax,8), %r10    /* pointer to B[i-1] */
    
    /* Process 4 elements at a time */
    mov     %rdx, %r11
    sar     $2, %r11                /* number of 4-element chunks */
    test    %r11, %r11
    jle     .scalar_pass1_remainder

.vector_pass1:
    movupd   -8(%r9), %xmm0         /* A[i-1] for 4 elements */
    movupd   (%r9), %xmm1           /* A[i] for 4 elements */
    movupd   8(%r9), %xmm2          /* A[i+1] for 4 elements */
    addpd    %xmm1, %xmm0
    addpd    %xmm2, %xmm0
    mulpd    .one_third(%rip), %xmm0
    movupd   %xmm0, -8(%r10)        /* B[i] for 4 elements */
    
    add     $32, %r9                /* advance by 4 doubles */
    add     $32, %r10
    add     $4, %rax                /* i += 4 */
    dec     %r11
    jnz     .vector_pass1

    /* Handle remaining elements (0-3) */
.scalar_pass1_remainder:
    mov     %rdx, %r11
    and     $3, %r11
    test    %r11, %r11
    jz      .second_pass

.scalar_loop1:
    movsd   -8(%r14,%rax,8), %xmm0  /* A[i-1] */
    addsd   (%r14,%rax,8), %xmm0    /* A[i] */
    addsd   8(%r14,%rax,8), %xmm0   /* A[i+1] */
    divsd   .three(%rip), %xmm0
    movsd   %xmm0, -8(%r15,%rax,8)  /* B[i] */
    inc     %rax
    dec     %r11
    jnz     .scalar_loop1

.second_pass:
    /* Second pass: A[i] = (B[i-1] + B[i] + B[i+1]) / 3.0 */
    mov     $1, %rax                /* i = 1 */
    
    /* Process i=1 separately */
    movsd   -8(%r15,%rax,8), %xmm0  /* B[0] */
    addsd   (%r15,%rax,8), %xmm0    /* B[1] */
    addsd   8(%r15,%rax,8), %xmm0   /* B[2] */
    divsd   .three(%rip), %xmm0
    movsd   %xmm0, -8(%r14,%rax,8)  /* A[1] */
    inc     %rax                    /* i = 2 */

    /* Vectorized main loop */
    mov     %rcx, %rdx
    sub     $1, %rdx
    lea     1(%r15,%rax,8), %r9     /* pointer to B[i-1] */
    lea     1(%r14,%rax,8), %r10    /* pointer to A[i-1] */
    
    mov     %rdx, %r11
    sar     $2, %r11
    test    %r11, %r11
    jle     .scalar_pass2_remainder

.vector_pass2:
    movupd   -8(%r9), %xmm0         /* B[i-1] for 4 elements */
    movupd   (%r9), %xmm1           /* B[i] for 4 elements */
    movupd   8(%r9), %xmm2          /* B[i+1] for 4 elements */
    addpd    %xmm1, %xmm0
    addpd    %xmm2, %xmm0
    mulpd    .one_third(%rip), %xmm0
    movupd   %xmm0, -8(%r10)        /* A[i] for 4 elements */
    
    add     $32, %r9
    add     $32, %r10
    add     $4, %rax
    dec     %r11
    jnz     .vector_pass2

.scalar_pass2_remainder:
    mov     %rdx, %r11
    and     $3, %r11
    test    %r11, %r11
    jz      .time_loop_end

.scalar_loop2:
    movsd   -8(%r15,%rax,8), %xmm0  /* B[i-1] */
    addsd   (%r15,%rax,8), %xmm0    /* B[i] */
    addsd   8(%r15,%rax,8), %xmm0   /* B[i+1] */
    divsd   .three(%rip), %xmm0
    movsd   %xmm0, -8(%r14,%rax,8)  /* A[i] */
    inc     %rax
    dec     %r11
    jnz     .scalar_loop2

.time_loop_end:
    inc     %r8                     /* t++ */
    jmp     .time_loop

.done:
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    pop     %rbp
    ret
    .size jacobi1d, .-jacobi1d

    .section .rodata
    .align 16
.one_third:
    .double 0.33333333333333333333
    .double 0.33333333333333333333
.three:
    .double 3.0
