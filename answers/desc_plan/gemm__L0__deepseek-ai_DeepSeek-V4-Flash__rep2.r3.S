    .text
    .globl gemm
    .type gemm, @function

gemm:
    # Save callee-saved integer registers
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    
    # Save callee-saved XMM registers (align stack to 16 bytes)
    subq    $64, %rsp
    movaps  %xmm6, 0(%rsp)
    movaps  %xmm7, 16(%rsp)
    movaps  %xmm8, 32(%rsp)
    movaps  %xmm9, 48(%rsp)
    subq    $32, %rsp
    movaps  %xmm10, 0(%rsp)
    movaps  %xmm11, 16(%rsp)
    
    # Copy arguments to callee-saved registers
    movq    %rdi, %rbx          # rbx = ni
    movq    %rsi, %rbp          # rbp = nj
    movq    %rdx, %r12          # r12 = nk
    movsd   %xmm0, %xmm8        # alpha
    movsd   %xmm1, %xmm9        # beta
    
    # Store original pointers in callee-saved registers
    movq    %rcx, %r13          # r13 = C
    movq    %r8,  %r14          # r14 = A
    movq    %r9,  %r15          # r15 = B
    
    # Outer loop over i (rax = 0 .. ni-1)
    xorq    %rax, %rax
.Louter_i:
    cmpq    %rbx, %rax
    jge     .Lend_gemm
    
    # Compute C row base: rdi = C + i*nj*8
    movq    %rax, %rdx
    imulq   %rbp, %rdx
    shlq    $3, %rdx
    leaq    (%r13,%rdx), %rdi   # rdi = current C row
    
    # Compute A row base: rsi = A + i*nk*8
    movq    %rax, %rdx
    imulq   %r12, %rdx
    shlq    $3, %rdx
    leaq    (%r14,%rdx), %rsi   # rsi = current A row
    
    # Beta scaling of C row (vectorized by 4)
    vbroadcastsd %xmm9, %ymm10
    xorq    %rcx, %rcx          # j counter for beta
    movq    %rdi, %r11          # pointer for beta loop
    
.Lbeta4:
    leaq    4(%rcx), %rdx
    cmpq    %rbp, %rdx
    jg      .Lbeta_scalar
    vmovupd (%r11), %ymm2
    vmulpd  %ymm10, %ymm2, %ymm2
    vmovupd %ymm2, (%r11)
    addq    $32, %r11
    addq    $4, %rcx
    jmp     .Lbeta4
    
.Lbeta_scalar:
    cmpq    %rbp, %rcx
    jge     .Lbeta_done
    movsd   (%r11), %xmm2
    mulsd   %xmm9, %xmm2
    movsd   %xmm2, (%r11)
    addq    $8, %r11
    incq    %rcx
    jmp     .Lbeta_scalar
    
.Lbeta_done:
    # K loop (rdx = 0 .. nk-1)
    xorq    %rdx, %rdx
    movq    %r15, %r9           # r9 = B row 0
    
.Lk_loop:
    cmpq    %r12, %rdx
    jge     .Lk_done
    
    # Load a = A[i][k], compute prod = alpha * a
    movsd   (%rsi), %xmm2
    mulsd   %xmm8, %xmm2        # xmm2 = prod
    vbroadcastsd %xmm2, %ymm11
    
    # Inner j loop
    xorq    %rcx, %rcx          # j counter
    movq    %rdi, %r10          # C pointer
    movq    %r9,  %r11          # B pointer
    
.Lj4:
    leaq    4(%rcx), %r8        # use r8 as temporary
    cmpq    %rbp, %r8
    jg      .Lj_scalar
    vmovupd (%r11), %ymm3
    vmulpd  %ymm11, %ymm3, %ymm3
    vmovupd (%r10), %ymm4
    vaddpd  %ymm3, %ymm4, %ymm4
    vmovupd %ymm4, (%r10)
    addq    $32, %r10
    addq    $32, %r11
    addq    $4, %rcx
    jmp     .Lj4
    
.Lj_scalar:
    cmpq    %rbp, %rcx
    jge     .Lj_done
    movsd   (%r11), %xmm3
    mulsd   %xmm2, %xmm3
    movsd   (%r10), %xmm4
    addsd   %xmm3, %xmm4
    movsd   %xmm4, (%r10)
    addq    $8, %r10
    addq    $8, %r11
    incq    %rcx
    jmp     .Lj_scalar
    
.Lj_done:
    # Advance A pointer by one double, B pointer by nj*8
    addq    $8, %rsi
    movq    %rbp, %rcx
    shlq    $3, %rcx
    addq    %rcx, %r9
    incq    %rdx
    jmp     .Lk_loop
    
.Lk_done:
    # Next i
    incq    %rax
    jmp     .Louter_i

.Lend_gemm:
    # Restore floating-point registers
    movaps  0(%rsp), %xmm10
    movaps  16(%rsp), %xmm11
    addq    $32, %rsp
    movaps  0(%rsp), %xmm6
    movaps  16(%rsp), %xmm7
    movaps  32(%rsp), %xmm8
    movaps  48(%rsp), %xmm9
    addq    $64, %rsp
    
    # Restore integer registers
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret
    .size gemm, .-gemm
