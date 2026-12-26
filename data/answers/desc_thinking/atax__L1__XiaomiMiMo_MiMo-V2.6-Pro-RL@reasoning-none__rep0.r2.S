    .text
    .globl atax
    .type atax, @function

atax:
    // Save callee-saved registers
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    
    // Args: rdi=m, rsi=n, rdx=A, rcx=x, r8=y, r9=tmp
    // Move to callee-saved for stable persistence across loop
    movq    %rdx, %r14          // r14 = A
    movq    %rcx, %r15          // r15 = x
    // r8 stays as y
    // r9 stays as tmp
    movq    %rdi, %rbx          // rbx = m
    movq    %rsi, %r13          // r13 = n
    
    // Check m == 0
    testq   %rbx, %rbx
    jz      .Ldone

    // 1. Zero out y (n doubles) at r8
    movq    %r13, %r10          // r10 = n
    movq    %r8,  %r11          // r11 = ptr
    vpxor   %ymm0, %ymm0, %ymm0

.Lzero_loop:
    cmpq    $8, %r10
    jb      .Lzero_scalar
    vmovdqu %ymm0, (%r11)
    addq    $32, %r11
    subq    $8, %r10
    jnz     .Lzero_loop
    jmp     .Lzero_done

.Lzero_scalar:
    movsd   %xmm0, (%r11)
    addq    $8, %r11
    decq    %r10
    jnz     .Lzero_scalar

.Lzero_done:

    xorq    %r12, %r12          // r12 = i (row index)

.Lrow_loop:
    cmpq    %r12, %rbx
    je      .Ldone

    // rax = i * n * 8 (byte offset for A)
    movq    %r12, %rax
    imulq   %r13, %rax
    leaq    (%r14, %rax, 8), %r11   // r11 = A_row ptr
    
    // tmp[i] address
    leaq    (%r9, %r12, 8), %r10

    // 2. Compute tmp[i] = dot(A[i], x)
    vxorpd  %xmm0, %xmm0, %xmm0
    xorq    %rax, %rax          // j = 0

.Ldot_scal:
    cmpq    %rax, %r13
    je      .Ldot_done
    
    vmovsd  (%r11, %rax, 8), %xmm1 
    vmulsd  (%r15, %rax, 8), %xmm1, %xmm1 
    vaddsd  %xmm1, %xmm0, %xmm0    
    
    incq    %rax
    jmp     .Ldot_scal

.Ldot_done:
    vmovsd  %xmm0, (%r10)
    
    // 3. y[j] += A[i][j] * tmp[i]
    // Broadcast
    vbroadcastsd %xmm0, %ymm2 
    
    xorq    %rax, %rax         // j = 0

.Ly_update_vec:
    movq    %r13, %rdx
    subq    %rax, %rdx         
    cmpq    $8, %rdx
    jb      .Ly_update_scal

    vmovupd (%r11, %rax, 8), %ymm1
    vmovupd (%r8,  %rax, 8), %ymm3
    
    vfmadd231pd %ymm2, %ymm1, %ymm3 
    
    vmovupd %ymm3, (%r8, %rax, 8)
    
    addq    $8, %rax
    jmp     .Ly_update_vec

.Ly_update_scal:
    cmpq    %rax, %r13
    je      .Lnext_row
    
    vmovsd  (%r11, %rax, 8), %xmm1 
    vmulsd  %xmm0, %xmm1, %xmm1    
    vmovsd  (%r8, %rax, 8), %xmm3  
    vaddsd  %xmm1, %xmm3, %xmm3    
    vmovsd  %xmm3, (%r8, %rax, 8)  
    
    incq    %rax
    jmp     .Ly_update_scal

.Lnext_row:
    incq    %r12
    jmp     .Lrow_loop

.Ldone:
    // Restore callee-saved registers
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret
