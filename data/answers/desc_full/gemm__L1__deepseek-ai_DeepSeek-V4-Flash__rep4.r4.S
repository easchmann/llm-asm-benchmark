.file "gemm.s"
.text
.globl gemm
.type gemm, @function

// void gemm(long ni, long nj, long nk,
//          double alpha, double beta,
//          double *C, const double *A, const double *B)
//
// Arguments:
//   rdi = ni
//   rsi = nj
//   rdx = nk
//   xmm0 = alpha
//   xmm1 = beta
//   rcx = C
//   r8  = A
//   r9  = B

gemm:
    pushq %rbp
    movq  %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    
    // Save parameters in callee-saved registers
    movq  %rdi, %r10       // ni
    movq  %rsi, %r11       // nj
    movq  %rdx, %r12       // nk
    movq  %rcx, %r13       // C
    movq  %r8,  %r14       // A
    movq  %r9,  %r15       // B
    
    // Broadcast alpha and beta
    vbroadcastsd %xmm0, %ymm8   // ymm8 = alpha
    vbroadcastsd %xmm1, %ymm9   // ymm9 = beta
    
    // Main loop over rows
    xorl  %ebx, %ebx       // i = 0
.L_row_loop:
    cmpq  %r10, %rbx
    jge   .L_done

    // Compute C row pointer: C + i*nj
    movq  %rbx, %rax
    imulq %r11, %rax
    leaq  (%r13,%rax,8), %rsi   // rsi = C_row
    
    // Compute A row pointer: A + i*nk
    movq  %rbx, %rax
    imulq %r12, %rax
    leaq  (%r14,%rax,8), %rdi   // rdi = A_row

    // Process columns of C row
    xorl  %ecx, %ecx       // j = 0
.L_col_loop:
    cmpq  %r11, %rcx
    jge   .L_next_row

    // Check if we have at least 4 columns remaining
    leaq  4(%rcx), %rax
    cmpq  %r11, %rax
    jg    .L_scalar_col

    // Process 4 columns at once
    // C[j..j+3] *= beta
    vmovupd (%rsi,%rcx,8), %ymm0
    vmulpd %ymm9, %ymm0, %ymm0
    vmovupd %ymm0, (%rsi,%rcx,8)

    // k loop for this block
    xorl  %edx, %edx       // k = 0
.L_k_loop_vec:
    cmpq  %r12, %rdx
    jge   .L_done_k_vec
    
    // A[i][k] broadcast
    vmovsd (%rdi,%rdx,8), %xmm0
    vbroadcastsd %xmm0, %ymm1   // ymm1 = A[i][k]
    
    // B[k][j..j+3]
    movq  %r15, %rax
    imulq %r11, %rdx
    leaq  (%rax,%rdx,8), %rax
    addq  %rcx, %rax
    vmovupd (%rax), %ymm2       // ymm2 = B[k][j..j+3]
    
    // alpha * A[i][k] * B[k][j..j+3]
    vmulpd %ymm1, %ymm2, %ymm3  // A[i][k] * B
    vmulpd %ymm8, %ymm3, %ymm3  // alpha * A * B
    
    // C += ...
    vmovupd (%rsi,%rcx,8), %ymm4
    vaddpd %ymm3, %ymm4, %ymm4
    vmovupd %ymm4, (%rsi,%rcx,8)
    
    incq  %rdx
    jmp   .L_k_loop_vec
    
.L_done_k_vec:
    addq  $4, %rcx
    jmp   .L_col_loop

.L_scalar_col:
    // Single column processing
    // C[j] *= beta
    vmovsd (%rsi,%rcx,8), %xmm0
    vmovddup %xmm9, %xmm1
    vmulsd %xmm0, %xmm1, %xmm0
    vmovsd %xmm0, (%rsi,%rcx,8)
    
    // k loop
    xorl  %edx, %edx
.L_k_scalar:
    cmpq  %r12, %rdx
    jge   .L_done_k_scalar
    
    // A[i][k]
    vmovsd (%rdi,%rdx,8), %xmm1
    
    // B[k][j]
    movq  %r15, %rax
    imulq %r11, %rdx
    leaq  (%rax,%rdx,8), %rax
    addq  %rcx, %rax
    vmovsd (%rax), %xmm2
    
    // alpha * A[i][k] * B[k][j]
    vmovddup %xmm8, %xmm3
    vmulsd %xmm1, %xmm3, %xmm3
    vmulsd %xmm2, %xmm3, %xmm3
    
    // C[j] += ...
    vmovsd (%rsi,%rcx,8), %xmm4
    vaddsd %xmm3, %xmm4, %xmm4
    vmovsd %xmm4, (%rsi,%rcx,8)
    
    incq  %rdx
    jmp   .L_k_scalar
    
.L_done_k_scalar:
    incq  %rcx
    jmp   .L_col_loop

.L_next_row:
    incq  %rbx
    jmp   .L_row_loop

.L_done:
    vzeroupper
    popq  %r15
    popq  %r14
    popq  %r13
    popq  %r12
    popq  %rbx
    popq  %rbp
    ret

.size gemm, .-gemm

.section .note.GNU-stack,"",@progbits
