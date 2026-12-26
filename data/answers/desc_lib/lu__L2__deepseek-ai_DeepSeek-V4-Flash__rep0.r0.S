.text
.globl lu
lu:
    # rdi = n (long)
    # rsi = A (double*)
    # rdx = ipiv (long*)
    
    pushq %rbp
    movq %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    subq $8, %rsp
    
    movq %rdi, %r15        # save n
    movq %rsi, %r12        # save A pointer
    movq %rdx, %r13        # save ipiv pointer
    
    # Initialize result (return value) to 0
    xorl %r14d, %r14d
    
    # Check if n == 0
    testq %r15, %r15
    jz .Lend
    
    # Main loop: k from 0 to n-1
    xorq %rbx, %rbx        # k = 0
    
.Louter_loop:
    cmpq %r15, %rbx
    jae .Lend
    
    # Find pivot: max |A[i][k]| for i >= k
    # Need A[i*n + k], i varies
    movq %rbx, %rax        # i = k
    movq %rbx, %rcx        # current best index = k
    movq %r15, %rdx
    imulq %rbx, %rdx       # rdx = k*n
    addq %rbx, %rdx        # memory offset for A[k][k]
    leaq (%r12,%rdx,8), %rsi  # address of A[k][k]
    
    vmovsd (%rsi), %xmm0   # max_val = A[k][k] (absolute)
    vandpd .Labs_mask(%rip), %xmm0, %xmm0
    movq %rbx, %rcx        # best index = k
    
    # Loop over i from k+1 to n-1
    leaq 1(%rbx), %rax     # i = k+1
    cmpq %r15, %rax
    jge .Lpivot_found
    
.Lfind_pivot_loop:
    # index = i*n + k
    movq %rax, %rdx
    imulq %r15, %rdx
    addq %rbx, %rdx
    vmovsd (%r12,%rdx,8), %xmm1
    vandpd .Labs_mask(%rip), %xmm1, %xmm1
    vcmpltsd %xmm1, %xmm0, %xmm2  # if max_val < abs_val
    vmovmskpd %xmm2, %r9d
    testl %r9d, %r9d
    jz .Lnext_i
    # update max and index
    vmovapd %xmm1, %xmm0
    movq %rax, %rcx
.Lnext_i:
    incq %rax
    cmpq %r15, %rax
    jl .Lfind_pivot_loop
    
.Lpivot_found:
    # Store pivot index ipiv[k]
    movq %rcx, (%r13,%rbx,8)
    
    # Check if pivot == 0
    # compute A[best][k]
    movq %rcx, %rdx
    imulq %r15, %rdx
    addq %rbx, %rdx
    vmovsd (%r12,%rdx,8), %xmm0
    vxorpd %xmm1, %xmm1, %xmm1
    vucomisd %xmm1, %xmm0
    jp .Lpivot_nonzero       # NaN -> treat as nonzero
    jnz .Lpivot_nonzero
    # pivot == 0: store zero, move to next k
    # Return k+1 after loop end
    leaq 1(%rbx), %r14
    jmp .Lskip_pivot
.Lpivot_nonzero:
    # Swap rows k and pivot_index if different
    cmpq %rbx, %rcx
    je .Lno_swap
    # swap row k and row pivot in A
    # for j = 0..n-1: swap A[k*n+j] and A[p*n+j]
    movq %rbx, %rax
    imulq %r15, %rax       # k*n
    movq %rcx, %rdx
    imulq %r15, %rdx       # p*n
    xorq %r8, %r8          # j = 0
    
.Lswap_loop:
    cmpq %r15, %r8
    jge .Lno_swap_done
    # temp = A[k*n+j]
    movq %rax, %r9
    addq %r8, %r9
    vmovsd (%r12,%r9,8), %xmm0
    # A[k*n+j] = A[p*n+j]
    movq %rdx, %r9
    addq %r8, %r9
    vmovsd (%r12,%r9,8), %xmm1
    movq %rax, %r9
    addq %r8, %r9
    vmovsd %xmm1, (%r12,%r9,8)
    # A[p*n+j] = temp
    movq %rdx, %r9
    addq %r8, %r9
    vmovsd %xmm0, (%r12,%r9,8)
    incq %r8
    jmp .Lswap_loop
.Lno_swap_done:
.Lno_swap:
    
    # Now compute multipliers and update submatrix
    # For i = k+1..n-1:
    #   A[i][k] /= A[k][k]
    #   Then for j = k+1..n-1:
    #       A[i][j] -= A[i][k] * A[k][j]
    
    # Get pivot value A[k][k] into a register
    movq %rbx, %rax
    imulq %r15, %rax
    addq %rbx, %rax
    vmovsd (%r12,%rax,8), %xmm0   # pivot
    
    movq %rbx, %rdx
    incq %rdx                     # i = k+1
    
.Lelim_loop_i:
    cmpq %r15, %rdx
    jge .Lend_elim
    # compute A[i][k] / pivot
    movq %rdx, %rax
    imulq %r15, %rax
    addq %rbx, %rax
    vmovsd (%r12,%rax,8), %xmm1
    vdivsd %xmm0, %xmm1, %xmm1
    vmovsd %xmm1, (%r12,%rax,8)   # store multiplier
    
    # Update row i: for j = k+1..n-1:
    # A[i][j] -= multiplier * A[k][j]
    movq %rdx, %rax
    imulq %r15, %rax
    addq %rbx, %rax
    leaq 1(%rbx), %r9        # j = k+1
    # Get base pointers
    # row i base: (i*n)
    movq %rdx, %r10
    imulq %r15, %r10
    # row k base: (k*n)
    movq %rbx, %r11
    imulq %r15, %r11
    
.Lelim_loop_j:
    cmpq %r15, %r9
    jge .Lnext_i_elim
    # A[i][j] -= mult * A[k][j]
    movq %r10, %rax
    addq %r9, %rax
    vmovsd (%r12,%rax,8), %xmm2
    movq %r11, %rax
    addq %r9, %rax
    vmovsd (%r12,%rax,8), %xmm3
    vmovapd %xmm1, %xmm4
    vmulsd %xmm3, %xmm4, %xmm4
    vsubsd %xmm4, %xmm2, %xmm2
    movq %r10, %rax
    addq %r9, %rax
    vmovsd %xmm2, (%r12,%rax,8)
    incq %r9
    jmp .Lelim_loop_j
    
.Lnext_i_elim:
    incq %rdx
    jmp .Lelim_loop_i
    
.Lend_elim:
    # Move to next k
    leaq 1(%rbx), %rbx
    jmp .Louter_loop
    
.Lskip_pivot:
    # Skip to next k without elimination
    leaq 1(%rbx), %rbx
    jmp .Louter_loop
    
.Lend:
    movq %r14, %rax         # return result
    addq $8, %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret
    
.section .rodata
.align 16
.Labs_mask:
    .quad 0x7fffffffffffffff
    .quad 0x7fffffffffffffff
