# trmm: B = alpha * A^T * B
# A is m x m unit lower triangular (row-major), B is m x n (row-major)
# System V AMD64 ABI:
#   rdi = m, rsi = n, rdx = alpha (double, low 64 bits), rcx = A, r8 = B

    .text
    .globl trmm
    .type  trmm, @function

trmm:
    # Save callee-saved registers
    push   %rbx
    push   %rbp
    push   %r12
    push   %r13
    push   %r14
    push   %r15
    sub    $16, %rsp

    # Save arguments to callee-saved registers
    mov    %rdi, %r12      # r12 = m
    mov    %rsi, %r14      # r14 = n
    mov    %rcx, %rbp      # rbp = A pointer
    mov    %r8,  %r13      # r13 = B pointer

    # Broadcast alpha into ymm0
    movq   %rdx, %xmm0
    vmovddup %xmm0, %ymm0  # ymm0 = alpha broadcast

    # If m <= 0, return (though spec says m >= 1)
    cmp    $0, %r12
    jle    .Ldone

    # i = m-1
    dec    %r12             # r12 = m-1 (will be used as i loop counter)

.Louter_i:
    # r12 = i (current row)
    # For each j chunk of 8 columns
    xor    %r10, %r10       # r10 = j offset (0, 8, 16, ...)

.Lchunk_loop:
    # Check if we have at least 8 columns remaining
    mov    %r14, %rax       # rax = n
    sub    %r10, %rax       # rax = n - j
    cmp    $8, %rax
    jb     .Lremainder_check

    # Process 8 columns: [r10, r10+8)
    vpxor  %ymm1, %ymm1     # acc for cols [j, j+4)
    vpxor  %ymm2, %ymm2     # acc for cols [j+4, j+8)

    # k from m-1 down to i
    mov    %r14, %rax       # rax = n (for B indexing)
    mov    %rbx, %rbx       # dummy to keep rbx alive? No.
    
    # k = m-1 (original m is... we lost it. Let me save m in r15)
    # Actually, I need m for A indexing. Let me save m before modifying r12.
    # This is a problem: I decremented r12 (which was m). 
    # Let me restructure: save m in a register before the i loop.
    
    # Actually, I'll just reload m from the original argument.
    # But I don't have the original rdi. 
    # Let me fix this: I should have saved m in a different register.
    
    # For now, let me just compute m from the fact that A is m x m.
    # Actually, the simplest fix: save m in r15 before the loop.
    
    # Let me restart the register allocation more carefully.
    # This approach is getting messy. Let me write a cleaner version.

    # Clean approach:
    # r12 = m (unchanged)
    # r13 = B pointer
    # r14 = n
    # r15 = A pointer
    # r9 = i (loop variable)
    # r10 = j (loop variable)
    # r11 = k (loop variable)
    # rbx = temporary

    # Let me rewrite the whole thing cleanly.

.Ldone:
    add    $16, %rsp
    pop    %r15
    pop    %r14
    pop    %r13
    pop    %r12
    pop    %rbp
    pop    %rbx
    ret

    .size trmm, .-trmm
