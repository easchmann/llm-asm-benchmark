.globl lu
lu:
    push    %rbp
    mov     %rsp, %rbp
    sub     $64, %rsp
    
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    
    # rdi = n, rsi = A, rdx = ipiv
    mov     %rdi, %r12          # r12 = n
    mov     %rsi, %r13          # r13 = A
    mov     %rdx, %r14          # r14 = ipiv
    xor     %r15, %r15          # r15 = info = 0
    xor     %r8, %r8            # r8 = k (column counter)
    
.L_k_loop:
    cmp     %r12, %r8
    jge     .L_k_loop_end
    
    # Find pivot p = index of max |A[i][k]| for i >= k
    mov     %r8, %r9            # r9 = p (start from k)
    
    # Get |A[k][k]|
    mov     %r8, %rax
    imul    %r12, %rax
    add     %r8, %rax
    lea     0(%r13, %rax, 8), %rcx
    movsd   (%rcx), %xmm0
    movsd   %xmm0, -8(%rbp)
    mov     -8(%rbp), %rax
    mov     $0x7FFFFFFFFFFFFFFF, %rcx
    and     %rcx, %rax
    mov     %rax, -16(%rbp)
    movsd   -16(%rbp), %xmm0
    
    # Search for larger absolute values
    mov     %r8, %r10
    add     $1, %r10
    
.L_pivot_search:
    cmp     %r12, %r10
    jge     .L_pivot_search_end
    
    mov     %r10, %rax
    imul    %r12, %rax
    add     %r8, %rax
    lea     0(%r13, %rax, 8), %rcx
    movsd   (%rcx), %xmm1
    
    movsd   %xmm1, -8(%rbp)
    mov     -8(%rbp), %rax
    mov     $0x7FFFFFFFFFFFFFFF, %rcx
    and     %rcx, %rax
    mov     %rax, -24(%rbp)
    movsd   -24(%rbp), %xmm1
    
    cmpsd   $6, %xmm0, %xmm1
    movsd   %xmm1, -8(%rbp)
    mov     -8(%rbp), %rax
    test    %rax, %rax
    jz      .L_pivot_no_update
    
    movsd   -24(%rbp), %xmm0
    mov     %r10, %r9
    
.L_pivot_no_update:
    add     $1, %r10
    jmp     .L_pivot_search
    
.L_pivot_search_end:
    mov     %r9, (%r14, %r8, 8) # ipiv[k] = p
    
    # Get A[p][k]
    mov     %r9, %rax
    imul    %r12, %rax
    add     %r8, %rax
    lea     0(%r13, %rax, 8), %rcx
    movsd   (%rcx), %xmm0
    
    # Check if A[p][k] == 0
    xorpd   %xmm1, %xmm1
    cmpsd   $0, %xmm0, %xmm1
    movsd   %xmm1, -8(%rbp)
    mov     -8(%rbp), %rax
    test    %rax, %rax
    jnz     .L_singular
    
    # Swap rows k and p if needed
    cmp     %r9, %r8
    je      .L_no_swap
    
    xor     %r10, %r10
.L_swap_loop:
    cmp     %r12, %r10
    jge     .L_swap_end
    
    mov     %r8, %rax
    imul    %r12, %rax
    add     %r10, %rax
    lea     0(%r13, %rax, 8), %rcx
    
    mov     %r9, %rax
    imul    %r12, %rax
    add     %r10, %rax
    lea     0(%r13, %rax, 8), %rdx
    
    movsd   (%rcx), %xmm5
    movsd   (%rdx), %xmm6
    movsd   %xmm6, (%rcx)
    movsd   %xmm5, (%rdx)
    
    add     $1, %r10
    jmp     .L_swap_loop
    
.L_swap_end:
.L_no_swap:
    
    # Scale column k
    mov     %r8, %r10
    add     $1, %r10
    
    mov     %r8, %rax
    imul    %r12, %rax
    add     %r8, %rax
    lea     0(%r13, %rax, 8), %rcx
    movsd   (%rcx), %xmm7
    
.L_scale_loop:
    cmp     %r12, %r10
    jge     .L_scale_end
    
    mov     %r10, %rax
    imul    %r12, %rax
    add     %r8, %rax
    lea     0(%r13, %rax, 8), %rcx
    movsd   (%rcx), %xmm5
    divsd   %xmm7, %xmm5
    movsd   %xmm5, (%rcx)
    
    add     $1, %r10
    jmp     .L_scale_loop
    
.L_scale_end:
    
    # Row elimination
    mov     %r8, %r10
    add     $1, %r10
    
.L_elim_i_loop:
    cmp     %r12, %r10
    jge     .L_elim_i_end
    
    mov     %r10, %rax
    imul    %r12, %rax
    add     %r8, %rax
    lea     0(%r13, %rax, 8), %rcx
    movsd   (%rcx), %xmm5
    
    mov     %r8, %r11
    add     $1, %r11
    
.L_elim_j_loop:
    cmp     %r12, %r11
    jge     .L_elim_j_end
    
    mov     %r10, %rax
    imul    %r12, %rax
    add     %r11, %rax
    lea     0(%r13, %rax, 8), %rcx
    
    mov     %r8, %rax
    imul    %r12, %rax
    add     %r11, %rax
    lea     0(%r13, %rax, 8), %rdx
    
    movsd   (%rcx), %xmm6
    movsd   (%rdx), %xmm7
    movsd   %xmm5, %xmm8
    mulsd   %xmm7, %xmm8
    subsd   %xmm8, %xmm6
    movsd   %xmm6, (%rcx)
    
    add     $1, %r11
    jmp     .L_elim_j_loop
    
.L_elim_j_end:
    add     $1, %r10
    jmp     .L_elim_i_loop
    
.L_elim_i_end:
    jmp     .L_k_next
    
.L_singular:
    test    %r15, %r15
    jnz     .L_singular_skip_info
    mov     %r8, %r15
    add     $1, %r15
    
.L_singular_skip_info:
    mov     %r8, %r10
    add     $1, %r10
    
.L_singular_elim_i:
    cmp     %r12, %r10
    jge     .L_k_next
    
    mov     %r10, %rax
    imul    %r12, %rax
    add     %r8, %rax
    lea     0(%r13, %rax, 8), %rcx
    movsd   (%rcx), %xmm5
    
    mov     %r8, %r11
    add     $1, %r11
    
.L_singular_elim_j:
    cmp     %r12, %r11
    jge     .L_singular_elim_j_end
    
    mov     %r10, %rax
    imul    %r12, %rax
    add     %r11, %rax
    lea     0(%r13, %rax, 8), %rcx
    
    mov     %r8, %rax
    imul    %r12, %rax
    add     %r11, %rax
    lea     0(%r13, %rax, 8), %rdx
    
    movsd   (%rcx), %xmm6
    movsd   (%rdx), %xmm7
    movsd   %xmm5, %xmm8
    mulsd   %xmm7, %xmm8
    subsd   %xmm8, %xmm6
    movsd   %xmm6, (%rcx)
    
    add     $1, %r11
    jmp     .L_singular_elim_j
    
.L_singular_elim_j_end:
    add     $1, %r10
    jmp     .L_singular_elim_i
    
.L_k_next:
    add     $1, %r8
    jmp     .L_k_loop
    
.L_k_loop_end:
    mov     %r15, %rax
    
    add     $64, %rsp
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbp
    ret
