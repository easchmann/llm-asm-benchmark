    .text
    .globl jacobi2d
    .type jacobi2d, @function

// void jacobi2d(long tsteps, long n, double *A, double *B)
// rdi = tsteps, rsi = n, rdx = A, rcx = B

jacobi2d:
    push    %rbp
    movq    %rsp, %rbp
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    
    // local variables:
    // rax = current step count
    // r8  = n
    // r9  = pointer to A (row i)
    // r10 = pointer to B (row i)
    // r11 = inner loop counter
    
    movq    %rsi, %r8               // r8 = n
    movq    %rdx, %r9               // r9 = A base
    movq    %rcx, %r10              // r10 = B base
    
    // tsteps loop
    xorl    %eax, %eax              // step = 0
.Lstep_loop:
    cmpq    %rax, %rdi
    je      .Ldone
    
    // ------------------------------------------------------------
    // First phase: compute B from A
    // for i = 1 .. n-2
    movq    $1, %r12                // i = 1
.Lrow_loop_B:
    leaq    -1(%r8), %r13
    cmpq    %r13, %r12
    jge     .Lphase2_start          // if i >= n-1, done first phase
    
    // compute row pointers
    imulq   %r8, %r12, %r14         // r14 = i*n
    leaq    (%r9,%r14,8), %r15      // A[i] pointer
    leaq    (%r10,%r14,8), %rbx     // B[i] pointer
    
    // j = 1 .. n-2
    movq    $1, %r13                // j = 1
.Lcol_loop_B:
    leaq    -1(%r8), %r11
    cmpq    %r11, %r13
    jge     .Lnext_row_B
    
    // compute addresses
    movq    %r13, %r11
    imulq   %r8, %r11              // r11 = j*n (not used this way we use offsets)
 
    // pointers for this column
    // B[i][j] = 0.2*( A[i][j] + A[i][j-1] + A[i][j+1] + A[i+1][j] + A[i-1][j] )
    
    // A[i][j]
    movsd   (%r15,%r13,8), %xmm0
    // A[i][j-1]
    movsd   -8(%r15,%r13,8), %xmm1
    addpd   %xmm1, %xmm0
    // A[i][j+1]
    movsd   8(%r15,%r13,8), %xmm1
    addpd   %xmm1, %xmm0
    // A[i+1][j]
    movq    %r15, %r11
    addq    %r8, %r11
    movsd   (%r11,%r13,8), %xmm1
    addpd   %xmm1, %xmm0
    // A[i-1][j]
    movq    %r15, %r11
    subq    %r8, %r11
    movsd   (%r11,%r13,8), %xmm1
    addpd   %xmm1, %xmm0
    
    // multiply by 0.2
    mulsd   .Ltwo_dec(%rip), %xmm0
    
    // store to B[i][j]
    movsd   %xmm0, (%rbx,%r13,8)
    
    // next j
    incq    %r13
    jmp     .Lcol_loop_B
    
.Lnext_row_B:
    incq    %r12
    jmp     .Lrow_loop_B
    
.Lphase2_start:
    // ------------------------------------------------------------
    // Second phase: compute A from B (swap roles)
    movq    $1, %r12                // i = 1
.Lrow_loop_A:
    leaq    -1(%r8), %r13
    cmpq    %r13, %r12
    jge     .Lphase_done            // if i >= n-1, done both phases
    
    imulq   %r8, %r12, %r14
    leaq    (%r10,%r14,8), %r15     // B[i] pointer
    leaq    (%r9,%r14,8), %rbx      // A[i] pointer
    
    movq    $1, %r13                // j = 1
.Lcol_loop_A:
    leaq    -1(%r8), %r11
    cmpq    %r11, %r13
    jge     .Lnext_row_A
    
    // B[i][j]
    movsd   (%r15,%r13,8), %xmm0
    // B[i][j-1]
    movsd   -8(%r15,%r13,8), %xmm1
    addpd   %xmm1, %xmm0
    // B[i][j+1]
    movsd   8(%r15,%r13,8), %xmm1
    addpd   %xmm1, %xmm0
    // B[i+1][j]
    movq    %r15, %r11
    addq    %r8, %r11
    movsd   (%r11,%r13,8), %xmm1
    addpd   %xmm1, %xmm0
    // B[i-1][j]
    movq    %r15, %r11
    subq    %r8, %r11
    movsd   (%r11,%r13,8), %xmm1
    addpd   %xmm1, %xmm0
    
    mulsd   .Ltwo_dec(%rip), %xmm0
    movsd   %xmm0, (%rbx,%r13,8)
    
    incq    %r13
    jmp     .Lcol_loop_A
    
.Lnext_row_A:
    incq    %r12
    jmp     .Lrow_loop_A
    
.Lphase_done:
    // next tstep
    incq    %rax
    jmp     .Lstep_loop
    
.Ldone:
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    pop     %rbp
    ret

    .section .rodata
.Ltwo_dec:
    .double 0.2
    .size jacobi2d, .-jacobi2d
