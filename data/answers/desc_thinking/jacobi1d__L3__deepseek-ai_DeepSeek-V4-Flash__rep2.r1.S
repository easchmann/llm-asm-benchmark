    .text
    .globl jacobi1d
    .type jacobi1d, @function

// void jacobi1d(long tsteps, long n, double *A, double *B)
// Arguments:
//   rdi = tsteps
//   rsi = n
//   rdx = A
//   rcx = B

jacobi1d:
    push    %rbp
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    
    // Compute n-2 = number of interior elements
    mov     %rsi, %r8
    sub     $2, %r8                     // r8 = interior count
    
    // If n <= 2, return (but n>=3 per spec)
    test    %r8, %r8
    jle     .Ldone
    
    // Main loop over tsteps
    xor     %r9, %r9                    // t = 0
.Ltloop:
    cmp     %rdi, %r9
    jge     .Ldone
    
    // ---- Update B from A ----
    xor     %r10, %r10                  // i = 0 (relative to interior)
.LBloop:
    cmp     %r8, %r10
    jge     .LBdone
    
    mov     %r10, %rax
    inc     %rax                        // index = i+1
    lea     (%rdx,%rax,8), %r11         // &A[i+1]
    
    // Load A[i], A[i+1], A[i+2]
    movsd   (%r11), %xmm0               // A[i+1]
    movsd   -8(%r11), %xmm1             // A[i]
    movsd   8(%r11), %xmm2              // A[i+2]
    
    addsd   %xmm1, %xmm0
    addsd   %xmm2, %xmm0
    divsd   .Lthree(%rip), %xmm0        // average
    
    lea     (%rcx,%rax,8), %r11         // &B[i+1]
    movsd   %xmm0, (%r11)
    
    inc     %r10
    jmp     .LBloop
.LBdone:
    
    // ---- Update A from B ----
    xor     %r10, %r10                  // i = 0
.LAloop:
    cmp     %r8, %r10
    jge     .LAdone
    
    mov     %r10, %rax
    inc     %rax                        // index = i+1
    lea     (%rcx,%rax,8), %r11         // &B[i+1]
    
    // Load B[i], B[i+1], B[i+2]
    movsd   (%r11), %xmm0               // B[i+1]
    movsd   -8(%r11), %xmm1             // B[i]
    movsd   8(%r11), %xmm2              // B[i+2]
    
    addsd   %xmm1, %xmm0
    addsd   %xmm2, %xmm0
    divsd   .Lthree(%rip), %xmm0        // average
    
    lea     (%rdx,%rax,8), %r11         // &A[i+1]
    movsd   %xmm0, (%r11)
    
    inc     %r10
    jmp     .LAloop
.LAdone:
    
    inc     %r9
    jmp     .Ltloop
    
.Ldone:
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    pop     %rbp
    ret

    .section .rodata
.Lthree:
    .double 3.0
.Lend:
    .size jacobi1d, .Lend-jacobi1d
