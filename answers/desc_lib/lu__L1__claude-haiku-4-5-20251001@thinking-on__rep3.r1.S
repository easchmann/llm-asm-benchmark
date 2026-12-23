.globl lu
lu:
    push    %rbp
    mov     %rsp, %rbp
    sub     $96, %rsp        # 32 bytes for 4 registers + 64 for locals
    mov     %r12, -8(%rbp)
    mov     %r13, -16(%rbp)
    mov     %r14, -24(%rbp)
    mov     %r15, -32(%rbp)
    
    # rdi = n, rsi = A, rdx = ipiv
    mov     %rdi, %r12
    mov     %rsi, %r13
    mov     %rdx, %r14
    xor     %r15, %r15          # r15 = info = 0
    xor     %r8, %r8            # r8 = k
    
.L_k_loop:
    cmp     %r12, %r8
    jge     .L_k_loop_end
    
    mov     %r8, %r9            # r9 = p
    
    # Get |A[k][k]|
    mov     %r8, %rax
    imul    %r12, %rax
    add     %r8, %rax
    lea     0(%r13, %rax, 8), %rcx
    movsd   (%rcx), %xmm0
    movsd   %xmm0, -40(%rbp)
    mov     -40(%rbp), %rax
    mov     $0x7FFFFFFFFFFFFFFF, %rcx
    and     %rcx, %rax
    mov     %rax, -48(%rbp)
    movsd   -48(%rbp), %xmm0
    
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
    
    movsd   %xmm1, -40(%rbp)
    mov     -40(%rbp), %rax
    mov     $0x7FFFFFFFFFFFFFFF, %rcx
    and     %rcx, %rax
    mov     %rax, -56(%rbp)
    movsd   -56(%rbp), %xmm1
    
    cmpsd   $6, %xmm0, %xmm1
    movsd   %xmm1, -40(%rbp)
    mov     -40(%rbp), %rax
    test    %rax, %rax
    jz      .L_pivot_no_update
    
    movsd   -56(%rbp), %xmm0
    mov     %r10, %r9
    
.L_pivot_no_update:
    add     $1, %r10
    jmp     .L_pivot_search
    
.L_pivot_search_end:
    mov     %r9, (%r14, %r8, 8)
    
    mov     %r9, %rax
    imul    %r12, %rax
    add     %r8, %rax
    lea     0(%r13, %rax, 8), %rcx
    movsd   (%rcx), %xmm0
    
    xorpd   %xmm1, %xmm1
    cmpsd   $0, %xmm0, %xmm1
    movsd   %xmm1, -40(%rbp)
    mov     -40(%rbp), %rax
    test    %rax, %rax
    jnz     .L_singular
    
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
    
    mov     -8(%rbp), %r12
    mov     -16(%rbp), %r13
    mov     -24(%rbp), %r14
    mov     -32(%rbp), %r15
    mov     %rbp, %rsp
    pop     %rbp
    ret
