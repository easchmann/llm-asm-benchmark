    .text
    .globl jacobi2d
    .type jacobi2d, @function

jacobi2d:
    // Arguments (System V ABI):
    // %rdi: tsteps
    // %rsi: n
    // %rdx: A
    // %rcx: B

    // Save callee-saved registers
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    
    // Allocate stack for local variables (32 bytes to maintain alignment)
    subq    $32, %rsp

    // Store initialized variables on the stack for safety against register pressure
    movq    %rdi, (%rsp)            // tsteps
    movq    %rsi, 8(%rsp)           // n
    movq    %rcx, 16(%rsp)          // B
    movq    %rdx, 24(%rsp)          // A

    // Load 0.2 into xmm15. We first store 0.2 to the stack, then broadcast it to avoid constant memory access.
    subq    $8, %rsp
    movabsq $0x3FC999999999999A, %rax
    movq    %rax, (%rsp)
    movddup (%rsp), %xmm15         // xmm15 = [0.2, 0.2]
    addq    $8, %rsp

.Ltime_loop:
    cmpl    $0, (%rsp)
    jle     .Ldone

    // Pass A -> B
    movq    8(%rsp), %rsi          // n
    movq    16(%rsp), %r15         // dst = B
    movq    24(%rsp), %r14         // src = A
    
    // Compute row limit for i loop: i < n - 1
    subq    $1, %rsi               // rsi = n - 1
    movq    $1, %r9                // i = 1

.Li_AB:
    cmpq    %rsi, %r9
    jge     .Li_AB_done
    
    // Compute pointers to current, previous, and next rows in src (A)
    // src_curr = A + i * n
    movq    %r9, %rax
    imulq   %rsi, %rax
    addq    %r9, %rax              // rax = i * n
    leaq    (%r14, %rax, 8), %r8   // r8 = &A[i*n]
    leaq    (%r14, %rax, 8), %r9   // Temporary, will compute prev/next properly below
    leaq    (%r15, %rax, 8), %rdi  // rdi = &B[i*n]
    
    // Correct row calculation using n
    // let's just do it simply.
    movq    %r9, %rax              // rax = i
    imulq   8(%rsp), %rax          // rax = i * n
    leaq    (%r14, %rax, 8), %rsi  // rsi = src_curr
    leaq    (%r15, %rax, 8), %rdi  // rdi = dst_curr
    
    // Calculate (i-1)*n offset
    movq    %rax, %r12
    subq    8(%rsp), %r12          // r12 = (i-1)*n
    leaq    (%r14, %r12, 8), %r12  // r12 = src_prev
    
    // Calculate (i+1)*n offset
    movq    %rax, %r13
    addq    8(%rsp), %r13          // r13 = (i+1)*n
    leaq    (%r14, %r13, 8), %r13  // r13 = src_next
    
    // Inner loop limit: j < n - 1. n-1 is in (%rsp) + 8 minus 1? No, we need n.
    movq    8(%rsp), %r10
    subq    $1, %r10               // r10 = n - 1
    movq    $1, %rbx               // j = 1

.Lj_AB:
    cmpq    %r10, %rbx
    jge     .Lj_AB_done
    
    // Calculate offset j*8
    movq    %rbx, %r11
    shlq    $3, %r11               // r11 = j * 8
    
    // Vectorized calculation (SSE2 size 2)
    movsd   (%rsi, %r11), %xmm0
    addsd   -8(%rsi, %r11), %xmm0
    addsd   8(%rsi, %r11), %xmm0
    addsd   (%r12, %r11), %xmm0
    addsd   (%r13, %r11), %xmm0
    mulsd   %xmm15, %xmm0
    movsd   %xmm0, (%rdi, %r11)
    
    incq    %rbx
    jmp     .Lj_AB

.Lj_AB_done:
    incq    %r9
    movq    8(%rsp), %rsi          // Restore n-1 limit for i loop comparison
    subq    $1, %rsi
    jmp     .Li_AB

.Li_AB_done:
    // Pass B -> A
    movq    8(%rsp), %rsi          // n
    movq    24(%rsp), %r15         // dst = A
    movq    16(%rsp), %r14         // src = B
    
    subq    $1, %rsi               // rsi = n - 1
    movq    $1, %r9                // i = 1

.Li_BA:
    cmpq    %rsi, %r9
    jge     .Li_BA_done
    
    movq    %r9, %rax
    imulq   8(%rsp), %rax          // rax = i * n
    leaq    (%r14, %rax, 8), %rsi  // rsi = src_curr
    leaq    (%r15, %rax, 8), %rdi  // rdi = dst_curr
    
    movq    %rax, %r12
    subq    8(%rsp), %r12
    leaq    (%r14, %r12, 8), %r12
    
    movq    %rax, %r13
    addq    8(%rsp), %r13
    leaq    (%r14, %r13, 8), %r13
    
    movq    8(%rsp), %r10
    subq    $1, %r10
    movq    $1, %rbx

.Lj_BA:
    cmpq    %r10, %rbx
    jge     .Lj_BA_done
    
    movq    %rbx, %r11
    shlq    $3, %r11
    
    movsd   (%rsi, %r11), %xmm0
    addsd   -8(%rsi, %r11), %xmm0
    addsd   8(%rsi, %r11), %xmm0
    addsd   (%r12, %r11), %xmm0
    addsd   (%r13, %r11), %xmm0
    mulsd   %xmm15, %xmm0
    movsd   %xmm0, (%rdi, %r11)
    
    incq    %rbx
    jmp     .Lj_BA

.Lj_BA_done:
    incq    %r9
    movq    8(%rsp), %rsi
    subq    $1, %rsi
    jmp     .Li_BA

.Li_BA_done:
    // Decrement tsteps
    decq    (%rsp)
    jmp     .Ltime_loop

.Ldone:
    addq    $32, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

    .size jacobi2d, .-jacobi2d
