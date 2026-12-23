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
    subq $40, %rsp

    xorl %r12d, %r12d       # info = 0
    testq %rdi, %rdi
    jle .Lreturn

    movq %rdi, %r14         # n
    movq %rsi, %r13         # A
    movq %rdx, %r15         # ipiv
    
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
    # Swap rows if needed
    cmpq %rbx, %rcx
    je .Lno_swap
    
    # Precompute row offsets
    movq %rbx, %rax
    imulq %r14, %rax        # rax = k*n
    shlq $3, %rax           # rax = k*n*8
    movq %rcx, %rdx
    imulq %r14, %rdx        # rdx = p*n
    shlq $3, %rdx           # rdx = p*n*8
    
    # Swap elements
    xorl %r8d, %r8d
.Lswap_cols:
    movq %rbx, %r9
    imulq %r14, %r9
    addq %r8, %r9
    shlq $3, %r9
    movq (%r13,%r9), %r10
    movq %rcx, %r11
    imulq %r14, %r11
    addq %r8, %r11
    shlq $3, %r11
    movq (%r13,%r11), %r12
    movq %r12, (%r13,%r9)
    movq %r10, (%r13,%r11)
    incq %r8
    cmpq %r14, %r8
    jl .Lswap_cols
    movq %r12, %r12         # restore info (r12 was clobbered)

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
    # Update trailing submatrix (vectorized)
    leaq 1(%rbx), %rcx      # i = k+1
    cmpq %r14, %rcx
    jge .Lk_next

    # Precompute A[k][k+1..n-1] row offset
    movq %rbx, %rax
    imulq %r14, %rax
    leaq (%r13,%rax,8), %rdx  # &A[k][0]

.Lupdate_i:
    # A[i][k] value
    movq %rcx, %rax
    imulq %r14, %rax
    addq %rbx, %rax
    leaq (%r13,%rax,8), %r8
    movsd (%r8), %xmm4      # A[i][k]
    
    # Broadcast A[i][k] to all lanes
    movddup %xmm4, %xmm5    # xmm5 = [A[i][k], A[i][k]]

    # Process j in blocks of 2
    leaq 1(%rbx), %rsi      # j = k+1
    leaq (%rdx,%rbx,8), %r9 # &A[k][k]
    addq $8, %r9            # &A[k][k+1]
    
    # A[i][k+1..n-1] row start
    movq %rcx, %rax
    imulq %r14, %rax
    leaq (%r13,%rax,8), %r10
    leaq (%r10,%rbx,8), %r10
    addq $8, %r10           # &A[i][k+1]

    # Compute remaining columns count
    movq %r14, %r11
    subq %rbx, %r11
    decq %r11               # number of columns to update = n - (k+1)

    # Process 2 at a time
    movq %r11, %rax
    shrq $1, %rax           # iterations for 2-wide

    xorl %edi, %edi
.Lupdate_j_vec:
    # Load A[k][j] and A[k][j+1]
    movupd (%r9,%rdi,8), %xmm0
    # Load A[i][j] and A[i][j+1]
    movupd (%r10,%rdi,8), %xmm1
    # FMA: A[i][j] -= A[i][k] * A[k][j]
    vfnmadd231pd %xmm5, %xmm0, %xmm1
    movupd %xmm1, (%r10,%rdi,8)
    addq $2, %rdi
    decq %rax
    jnz .Lupdate_j_vec

    # Handle odd column
    testq $1, %r11
    jz .Lupdate_i_next
    # Last column
    movsd (%r9,%rdi,8), %xmm0
    movsd (%r10,%rdi,8), %xmm1
    mulsd %xmm4, %xmm0
    subsd %xmm0, %xmm1
    movsd %xmm1, (%r10,%rdi,8)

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
    addq $40, %rsp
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
