    .text
    .globl spmv
    .type spmv, @function

spmv:
    # System V x86-64 calling convention:
    # %rdi = nrows
    # %rsi = ncols
    # %rdx = rowptr
    # %rcx = col
    # %r8  = val
    # %r9  = x
    # %r10 = y

    push   %rbp
    mov    %rsp, %rbp
    push   %rbx
    push   %r12
    push   %r13
    push   %r14
    push   %r15

    mov    %rdi, %r12      # r12 = nrows
    mov    %rdx, %r13      # r13 = rowptr
    mov    %rcx, %r14      # r14 = col
    mov    %r8,  %r15      # r15 = val
    mov    %r9,  %rbx      # rbx = x
    mov    %r10, %r11      # r11 = y (using r11 since r10 was y, but r11 is callee-saved? No, r11 is caller-saved. Let's use a different approach.)
    
    # Actually, let's use a cleaner register allocation:
    # r12 = nrows
    # r13 = rowptr
    # r14 = col
    # r15 = val
    # rbx = x
    # rsi = ncols (not really needed)
    # We'll use rdi as row index i
    # rax for temporary
    
    # Save r11? No, r11 is caller-saved. Let's use rdi for the loop variable i.
    
    xor    %edi, %edi       # i = 0
    test   %r12, %r12
    jle    .Lspmv_done

.Lspmv_outer:
    # rowptr[i] and rowptr[i+1]
    lea    (%r13, %rdi, 8), %r8
    mov    (%r8), %rax          # rowptr[i]
    mov    8(%r8), %rcx         # rowptr[i+1]
    
    xorpd  %xmm0, %xmm0         # accumulator = 0.0
    mov    %rax, %r11           # k = rowptr[i], using r11 as temp (caller-saved, OK)

    cmp    %rcx, %r11
    jge    .Lspmv_store

.Lspmv_inner:
    # col[k]
    mov    (%r14, %r11, 8), %r9
    # x[col[k]]
    movsd  (%rbx, %r9, 8), %xmm1
    # val[k]
    movsd  (%r15, %r11, 8), %xmm2
    mulsd  %xmm2, %xmm1
    addsd  %xmm1, %xmm0
    inc    %r11
    cmp    %rcx, %r11
    jl     .Lspmv_inner

.Lspmv_store:
    # y[i] = xmm0
    movsd  %xmm0, (%r10, %rdi, 8)
    inc    %rdi
    cmp    %r12, %rdi
    jl     .Lspmv_outer

.Lspmv_done:
    pop    %r15
    pop    %r14
    pop    %r13
    pop    %r12
    pop    %rbx
    pop    %rbp
    ret

    .size spmv, . - spmv
    .section .note.GNU-stack,"",@progbits
