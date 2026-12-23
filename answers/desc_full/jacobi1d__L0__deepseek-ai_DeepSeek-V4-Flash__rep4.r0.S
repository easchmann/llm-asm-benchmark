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
    lea     1(%r14), %rax           /* A + 1 */
    lea     1(%r15), %rbx           /* B + 1 */
    lea     -1(%r12), %rcx          /* n-3 (number of elements to process) */

    /* Vectorized: process in chunks of 4 */
    mov     %rcx, %rdx
    sar     $2, %rdx                /* chunks of 4 */
    test    %rdx, %rdx
    jle     .scalar_pass1

    mov     $1, %rsi                /* i = 1 */
.vector_pass1:
    /* Load A[i-1], A[i], A[i+1] for 4 elements */
    movupd   -8(%rax,%rsi,8), %xmm0    /* A[i-1] */
    movupd   (%rax,%rsi,8), %xmm1      /* A[i] */
    movupd   8(%rax,%rsi,8), %xmm2     /* A[i+1] */

    addpd    %xmm1, %xmm0
    addpd    %xmm2, %xmm0
    mulpd    .one_third(%rip), %xmm0
    
    movupd   16(%rax,%rsi,8), %xmm3    /* Next 4 elements */
    movupd   24(%rax,%rsi,8), %xmm4
    movupd   32(%rax,%rsi,8), %xmm5
    
    addpd    %xmm4, %xmm3
    addpd    %xmm5, %xmm3
    mulpd    .one_third(%rip), %xmm3
    
    movupd   %xmm0, -8(%rbx,%rsi,8)
    movupd   %xmm3, 8(%rbx,%rsi,8)
    
    add     $8, %rsi                /* i += 8 (process 4 elements twice) */
    dec     %rdx
    jnz     .vector_pass1

    /* Handle remaining elements */
    mov     %rcx, %rdx
    and     $3, %rdx
    test    %rdx, %rdx
    jz      .second_pass

.scalar_pass1:
    /* Process remaining scalar elements */
    mov     $1, %rsi                /* i = 1 */
.scalar_loop1:
    cmp     %r12, %rsi
    jg      .second_pass
    
    movsd   -8(%rax,%rsi,8), %xmm0  /* A[i-1] */
    addsd   (%rax,%rsi,8), %xmm0    /* A[i] */
    addsd   8(%rax,%rsi,8), %xmm0   /* A[i+1] */
    divsd   .three(%rip), %xmm0
    
    movsd   %xmm0, -8(%rbx,%rsi,8)  /* B[i] */
    inc     %rsi
    jmp     .scalar_loop1

.second_pass:
    /* Second pass: A[i] = (B[i-1] + B[i] + B[i+1]) / 3.0 */
    lea     1(%r15), %rax           /* B + 1 */
    lea     1(%r14), %rbx           /* A + 1 */
    mov     %rcx, %rdx              /* n-3 */
    
    /* Vectorized: process in chunks of 4 */
    mov     %rdx, %rsi
    sar     $2, %rsi
    test    %rsi, %rsi
    jle     .scalar_pass2

    mov     $1, %rdi                /* i = 1 */
.vector_pass2:
    /* Load B[i-1], B[i], B[i+1] for 4 elements */
    movupd   -8(%rax,%rdi,8), %xmm0    /* B[i-1] */
    movupd   (%rax,%rdi,8), %xmm1      /* B[i] */
    movupd   8(%rax,%rdi,8), %xmm2     /* B[i+1] */

    addpd    %xmm1, %xmm0
    addpd    %xmm2, %xmm0
    mulpd    .one_third(%rip), %xmm0
    
    movupd   16(%rax,%rdi,8), %xmm3    /* Next 4 */
    movupd   24(%rax,%rdi,8), %xmm4
    movupd   32(%rax,%rdi,8), %xmm5
    
    addpd    %xmm4, %xmm3
    addpd    %xmm5, %xmm3
    mulpd    .one_third(%rip), %xmm3
    
    movupd   %xmm0, -8(%rbx,%rdi,8)
    movupd   %xmm3, 8(%rbx,%rdi,8)
    
    add     $8, %rdi
    dec     %rsi
    jnz     .vector_pass2

    /* Handle remaining */
    mov     %rdx, %rsi
    and     $3, %rsi
    test    %rsi, %rsi
    jz      .time_loop_end

.scalar_pass2:
    mov     $1, %rdi                /* i = 1 */
.scalar_loop2:
    cmp     %r12, %rdi
    jg      .time_loop_end
    
    movsd   -8(%rax,%rdi,8), %xmm0  /* B[i-1] */
    addsd   (%rax,%rdi,8), %xmm0    /* B[i] */
    addsd   8(%rax,%rdi,8), %xmm0   /* B[i+1] */
    divsd   .three(%rip), %xmm0
    
    movsd   %xmm0, -8(%rbx,%rdi,8)  /* A[i] */
    inc     %rdi
    jmp     .scalar_loop2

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

    .section .rodata
    .align 16
.one_third:
    .double 0.33333333333333333333
    .double 0.33333333333333333333
.three:
    .double 3.0
    .size jacobi1d, .-jacobi1d
