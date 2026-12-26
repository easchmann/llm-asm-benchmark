    .text
    .globl lu
    .type lu, @function

lu:
    # Arguments: rdi = n, rsi = A, rdx = ipiv
    # Returns: info in rax
    
    pushq %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    subq $8, %rsp
    
    movq %rdi, %r14         # n
    movq %rsi, %r13         # A
    movq %rdx, %r15         # ipiv
    
    xorl %r12d, %r12d       # info = 0
    xorl %ebx, %ebx         # k = 0
    
.Lk_loop:
    # Find pivot row: p = max |A[i][k]| for i >= k
    movq %rbx, %rcx         # p = k
    movq %rbx, %rax
    imulq %r14, %rax
    addq %rbx, %rax
    leaq (%r13,%rax,8), %r8  # &A[k][k]
    movsd (%r8), %xmm0
    andpd .Labs_mask(%rip), %xmm0
    
    leaq 1(%rbx), %rdx      # i = k+1
    cmpq %r14, %rdx
    jge .Lpivot_done
    
.Lfind_pivot:
    movq %rdx, %rax
    imulq %r14, %rax
    addq %rbx, %rax
    leaq (%r13,%rax,8), %r8
    movsd (%r8), %xmm1
    andpd .Labs_mask(%rip), %xmm1
    ucomisd %xmm0, %xmm1
    jbe .Lnot_better
    movsd %xmm1, %xmm0
    movq %rdx, %rcx
.Lnot_better:
    incq %rdx
    cmpq %r14, %rdx
    jl .Lfind_pivot
    
.Lpivot_done:
    movq %rcx, (%r15,%rbx,8)  # ipiv[k] = p
    
    # Check A[p][k] != 0
    movq %rcx, %rax
    imulq %r14, %rax
    addq %rbx, %rax
    leaq (%r13,%rax,8), %r8
    movsd (%r8), %xmm1
    xorpd %xmm2, %xmm2
    ucomisd %xmm2, %xmm1
    jne .Ldo_pivot
    
    # A[p][k] == 0
    testq %r12, %r12
    jne .Lskip_pivot
    leaq 1(%rbx), %r12
    jmp .Lskip_pivot
    
.Ldo_pivot:
    # Swap rows k and p if needed
    cmpq %rbx, %rcx
    je .Lno_swap
    
    # Swap rows using byte pointers
    movq %rbx, %rax
    imulq %r14, %rax
    shlq $3, %rax           # offset for row k
    movq %rcx, %rdx
    imulq %r14, %rdx
    shlq $3, %rdx           # offset for row p
    
    xorl %r8d, %r8d         # column counter
.Lswap_cols:
    movq %rax, %r9
    addq %r8, %r9
    movq %rdx, %r10
    addq %r8, %r10
    movq (%r13,%r9), %r11
    movq (%r13,%r10), %rbp
    movq %rbp, (%r13,%r9)
    movq %r11, (%r13,%r10)
    addq $8, %r8
    cmpq %r14, %r8
    jl .Lswap_cols
    # Note: rbp is clobbered, but we'll re-save it below
    
.Lno_swap:
    # Scale below pivot: A[i][k] /= A[k][k]
    movq %rbx, %rax
    imulq %r14, %rax
    addq %rbx, %rax
    leaq (%r13,%rax,8), %r8
    movsd (%r8), %xmm3      # pivot value
    
    leaq 1(%rbx), %rcx      # i = k+1
    cmpq %r14, %rcx
    jge .Lskip_scale
    
.Lscale:
    movq %rcx, %rax
    imulq %r14, %rax
    addq %rbx, %rax
    leaq (%r13,%rax,8), %r9
    movsd (%r9), %xmm0
    divsd %xmm3, %xmm0
    movsd %xmm0, (%r9)
    incq %rcx
    cmpq %r14, %rcx
    jl .Lscale
    
.Lskip_scale:
    
.Lskip_pivot:
    # Update trailing submatrix
    leaq 1(%rbx), %rcx      # i = k+1
    cmpq %r14, %rcx
    jge .Lk_next
    
    # Precompute row offset for A[k][*]
    movq %rbx, %rax
    imulq %r14, %rax
    shlq $3, %rax
    movq %rax, %rdx         # row k offset
    
.Lupdate_i:
    # A[i][k] value
    movq %rcx, %rax
    imulq %r14, %rax
    addq %rbx, %rax
    leaq (%r13,%rax,8), %r8
    movsd (%r8), %xmm4      # A[i][k]
    
    # Broadcast A[i][k] to both lanes
    movddup %xmm4, %xmm5
    
    # Process columns j in blocks of 2
    leaq 1(%rbx), %rsi      # j = k+1
    movq %rsi, %rdi         # j counter
    
    # Compute A[k][k+1] address
    movq %rdx, %r9
    leaq (%r9,%rbx,8), %r9
    addq $8, %r9
    
    # Compute A[i][k+1] address
    movq %rcx, %rax
    imulq %r14, %rax
    shlq $3, %rax
    leaq (%rax,%rbx,8), %r10
    addq $8, %r10
    
    # Number of columns to update
    movq %r14, %r11
    subq %rbx, %r11
    decq %r11
    
    # Process 2 at a time
    movq %r11, %rax
    shrq $1, %rax           # iterations for 2-wide
    
    xorl %esi, %esi
.Lupdate_j_vec:
    movupd (%r9,%rsi,8), %xmm0
    movupd (%r10,%rsi,8), %xmm1
    vfnmadd231pd %xmm5, %xmm0, %xmm1
    movupd %xmm1, (%r10,%rsi,8)
    addq $2, %rsi
    decq %rax
    jnz .Lupdate_j_vec
    
    # Handle odd column
    testq $1, %r11
    jz .Lupdate_i_next
    
    # Last column
    movsd (%r9,%rsi,8), %xmm0
    movsd (%r10,%rsi,8), %xmm1
    mulsd %xmm4, %xmm0
    subsd %xmm0, %xmm1
    movsd %xmm1, (%r10,%rsi,8)
    
.Lupdate_i_next:
    incq %rcx
    cmpq %r14, %rcx
    jl .Lupdate_i
    
.Lk_next:
    incq %rbx
    cmpq %r14, %rbx
    jl .Lk_loop
    
.Lreturn:
    movq %r12, %rax
    addq $8, %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret
    
    .size lu, .-lu
    
    .section .rodata
.Labs_mask:
    .quad 0x7fffffffffffffff
    .quad 0x7fffffffffffffff
