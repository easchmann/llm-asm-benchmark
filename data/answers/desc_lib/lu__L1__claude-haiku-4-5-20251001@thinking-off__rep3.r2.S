.globl lu
.type lu, @function

lu:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    
    # Arguments: rdi=n, rsi=A, rdx=ipiv
    movq    %rdi, %r12        # r12 = n
    movq    %rsi, %r13        # r13 = A
    movq    %rdx, %r14        # r14 = ipiv
    xorl    %r15d, %r15d      # r15 = info = 0
    
    # k loop: for k from 0 to n-1
    xorl    %ebx, %ebx        # rbx = k
    
.L_k_loop:
    cmpq    %r12, %rbx
    jge     .L_k_end
    
    # Find pivot: p = argmax(|A[i][k]|) for i >= k
    movq    %rbx, %r8         # r8 = p = k
    
    # Get initial |A[k][k]|
    movq    %rbx, %r9
    imulq   %r12, %r9
    addq    %rbx, %r9         # r9 = k*n + k
    movsd   (%r13,%r9,8), %xmm0
    andpd   .LC_abs_mask(%rip), %xmm0  # xmm0 = |A[k][k]|
    
    # Loop through rows k+1 to n-1
    movq    %rbx, %rcx
    addq    $1, %rcx
    
.L_pivot_loop:
    cmpq    %r12, %rcx
    jge     .L_pivot_done
    
    movq    %rcx, %r9
    imulq   %r12, %r9
    addq    %rbx, %r9         # r9 = i*n + k
    movsd   (%r13,%r9,8), %xmm1
    andpd   .LC_abs_mask(%rip), %xmm1  # xmm1 = |A[i][k]|
    
    comisd  %xmm1, %xmm0      # compare max_val (xmm0) with current (xmm1)
    jae     .L_pivot_skip     # if max_val >= current, skip
    movsd   %xmm1, %xmm0      # update max_val
    movq    %rcx, %r8         # p = i
    
.L_pivot_skip:
    addq    $1, %rcx
    jmp     .L_pivot_loop
    
.L_pivot_done:
    movq    %r8, (%r14,%rbx,8)  # ipiv[k] = p
    
    # Check if A[p][k] != 0
    movq    %r8, %rcx
    imulq   %r12, %rcx
    addq    %rbx, %rcx        # rcx = p*n + k
    movsd   (%r13,%rcx,8), %xmm0
    xorpd   %xmm1, %xmm1      # xmm1 = 0.0
    comisd  %xmm0, %xmm1      # compare 0 with A[p][k]
    je      .L_zero_pivot
    
    # Non-zero pivot: swap rows k and p
    cmpq    %rbx, %r8
    je      .L_no_swap        # if k == p, skip swap
    
    # Swap rows k and p (all n columns)
    xorl    %ecx, %ecx        # rcx = j = 0
    
.L_swap_loop:
    cmpq    %r12, %rcx
    jge     .L_swap_done
    
    movq    %rbx, %r9
    imulq   %r12, %r9
    addq    %rcx, %r9         # r9 = k*n + j
    
    movq    %r8, %r10
    imulq   %r12, %r10
    addq    %rcx, %r10        # r10 = p*n + j
    
    movsd   (%r13,%r9,8), %xmm0
    movsd   (%r13,%r10,8), %xmm1
    movsd   %xmm1, (%r13,%r9,8)
    movsd   %xmm0, (%r13,%r10,8)
    
    addq    $1, %rcx
    jmp     .L_swap_loop
    
.L_swap_done:
.L_no_swap:
    
    # Divide A[i][k] by A[k][k] for i from k+1 to n-1
    movq    %rbx, %rcx
    imulq   %r12, %rcx
    addq    %rbx, %rcx        # rcx = k*n + k
    movsd   (%r13,%rcx,8), %xmm2  # xmm2 = A[k][k]
    
    movq    %rbx, %rcx
    addq    $1, %rcx           # rcx = i = k+1
    
.L_divide_loop:
    cmpq    %r12, %rcx
    jge     .L_divide_done
    
    movq    %rcx, %r9
    imulq   %r12, %r9
    addq    %rbx, %r9         # r9 = i*n + k
    movsd   (%r13,%r9,8), %xmm0
    divsd   %xmm2, %xmm0
    movsd   %xmm0, (%r13,%r9,8)
    
    addq    $1, %rcx
    jmp     .L_divide_loop
    
.L_divide_done:
    
    # Update matrix: A[i][j] -= A[i][k] * A[k][j] for i,j > k
    movq    %rbx, %rcx
    addq    $1, %rcx           # rcx = i = k+1
    
.L_i_loop:
    cmpq    %r12, %rcx
    jge     .L_matrix_update_done
    
    # Get A[i][k]
    movq    %rcx, %r9
    imulq   %r12, %r9
    addq    %rbx, %r9         # r9 = i*n + k
    movsd   (%r13,%r9,8), %xmm3  # xmm3 = A[i][k]
    
    movq    %rbx, %r10
    addq    $1, %r10           # r10 = j = k+1
    
.L_j_loop:
    cmpq    %r12, %r10
    jge     .L_j_loop_done
    
    # A[i][j] -= A[i][k] * A[k][j]
    movq    %rcx, %r9
    imulq   %r12, %r9
    addq    %r10, %r9         # r9 = i*n + j
    
    movq    %rbx, %r11
    imulq   %r12, %r11
    addq    %r10, %r11        # r11 = k*n + j
    
    movsd   (%r13,%r9,8), %xmm0    # xmm0 = A[i][j]
    movsd   (%r13,%r11,8), %xmm1   # xmm1 = A[k][j]
    mulsd   %xmm3, %xmm1           # xmm1 = A[i][k] * A[k][j]
    subsd   %xmm1, %xmm0           # xmm0 = A[i][j] - A[i][k]*A[k][j]
    movsd   %xmm0, (%r13,%r9,8)
    
    addq    $1, %r10
    jmp     .L_j_loop
    
.L_j_loop_done:
    addq    $1, %rcx
    jmp     .L_i_loop
    
.L_matrix_update_done:
    jmp     .L_k_next
    
.L_zero_pivot:
    # Zero pivot: check if info is still 0
    cmpq    $0, %r15
    jne     .L_k_next
    movq    %rbx, %r15
    addq    $1, %r15           # info = k + 1
    
    # Still do the rank-1 update with zero pivot
    movq    %rbx, %rcx
    addq    $1, %rcx           # rcx = i = k+1
    
.L_i_loop_zero:
    cmpq    %r12, %rcx
    jge     .L_k_next
    
    movq    %rcx, %r9
    imulq   %r12, %r9
    addq    %rbx, %r9         # r9 = i*n + k
    movsd   (%r13,%r9,8), %xmm3   # xmm3 = A[i][k]
    
    movq    %rbx, %r10
    addq    $1, %r10           # r10 = j = k+1
    
.L_j_loop_zero:
    cmpq    %r12, %r10
    jge     .L_j_loop_zero_done
    
    movq    %rcx, %r9
    imulq   %r12, %r9
    addq    %r10, %r9         # r9 = i*n + j
    
    movq    %rbx, %r11
    imulq   %r12, %r11
    addq    %r10, %r11        # r11 = k*n + j
    
    movsd   (%r13,%r9,8), %xmm0
    movsd   (%r13,%r11,8), %xmm1
    mulsd   %xmm3, %xmm1
    subsd   %xmm1, %xmm0
    movsd   %xmm0, (%r13,%r9,8)
    
    addq    $1, %r10
    jmp     .L_j_loop_zero
    
.L_j_loop_zero_done:
    addq    $1, %rcx
    jmp     .L_i_loop_zero
    
.L_k_next:
    addq    $1, %rbx
    jmp     .L_k_loop
    
.L_k_end:
    movq    %r15, %rax        # return info
    
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

.section .rodata
.LC_abs_mask:
    .quad 0x7fffffffffffffff
