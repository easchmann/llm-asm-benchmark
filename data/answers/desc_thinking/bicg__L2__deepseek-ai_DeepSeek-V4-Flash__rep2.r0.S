.globl bicg
.type bicg, @function

.text
bicg:
    # Prologue
    pushq %rbp
    movq %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    subq $40, %rsp

    # Arguments:
    # rdi = m
    # rsi = n
    # rdx = A
    # rcx = s
    # r8  = q
    # r9  = p
    # 16(%rbp) = r

    # Save arguments in callee-saved registers
    movq %rdi, %r12          # m
    movq %rsi, %r13          # n
    movq %rdx, %r14          # A
    movq %rcx, %r15          # s
    movq %r8, %rbx           # q
    movq %r9, %rax           # p
    movq 16(%rbp), %r10      # r

    # Zero out s[0..m-1] and q[0..n-1]
    xorps %xmm0, %xmm0
    movq %r15, %rdi
    xorl %esi, %esi
    movq %r12, %rdx
    call memset_local

    movq %rbx, %rdi
    xorl %esi, %esi
    movq %r13, %rdx
    call memset_local

    # Compute q = A * p
    # For each i in 0..n-1:
    #   q[i] = sum_{j=0}^{m-1} A[i*m + j] * p[j]
    # Use SIMD: for each row, process 4 columns at a time

    xorl %r11d, %r11d        # i = 0 (row index)
.Lq_outer:
    cmpq %r13, %r11          # if i >= n, done
    jge .Lq_done

    movq %r11, %rcx
    imulq %r12, %rcx         # i*m (offset into A)
    leaq (%r14,%rcx,8), %rdi # ptr to A[i][0]
    leaq (%rbx,%r11,8), %rsi # ptr to q[i]

    xorps %xmm0, %xmm0       # accumulator
    movq %r12, %rdx          # remaining columns count
    movq %rax, %rcx          # p pointer

    cmpq $4, %rdx
    jl .Lq_scalar

    # 4-wide loop
    .p2align 4
.Lq_vec4:
    vmovupd (%rdi), %ymm1    # 4 elements of A row
    vmovupd (%rcx), %ymm2    # 4 elements of p
    vfmadd231pd %ymm1, %ymm2, %ymm0
    addq $32, %rdi
    addq $32, %rcx
    subq $4, %rdx
    cmpq $4, %rdx
    jge .Lq_vec4

    # Reduce ymm0 to scalar
    vextractf128 $1, %ymm0, %xmm1
    vaddpd %xmm1, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0
    vmovsd %xmm0, (%rsi)     # store low double

    # Handle remaining columns
.Lq_scalar:
    cmpq $0, %rdx
    je .Lq_row_done
    movsd (%rdi), %xmm1
    movsd (%rcx), %xmm2
    mulsd %xmm2, %xmm1
    addsd (%rsi), %xmm1
    movsd %xmm1, (%rsi)
    addq $8, %rdi
    addq $8, %rcx
    subq $1, %rdx
    jmp .Lq_scalar

.Lq_row_done:
    incq %r11
    jmp .Lq_outer

.Lq_done:

    # Compute s = A^T * r
    # s[j] = sum_{i=0}^{n-1} A[i*m + j] * r[i]
    # For each j, iterate over rows i

    # Zero s again (already zeroed, but just in case)
    # We'll accumulate directly into s

    xorl %r11d, %r11d        # j = 0
.Ls_outer:
    cmpq %r12, %r11
    jge .Ls_done

    movq %r11, %rax          # j
    movq %r14, %rcx          # A pointer
    movq %r10, %rdx          # r pointer
    movq %r13, %r8           # n remaining
    xorps %xmm0, %xmm0       # accumulator

    # For each row i, add A[i*m+j] * r[i]
    .p2align 4
.Ls_inner:
    cmpq $0, %r8
    je .Ls_row_done
    movsd (%rcx,%rax,8), %xmm1  # A[i*m+j]
    movsd (%rdx), %xmm2          # r[i]
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    addq %r12, %rcx              # advance A to next row (i+1)
    addq $8, %rdx                # advance r to next element
    subq $1, %r8
    jmp .Ls_inner

.Ls_row_done:
    movq %r15, %rcx
    movsd %xmm0, (%rcx,%r11,8)
    incq %r11
    jmp .Ls_outer

.Ls_done:

    # Epilogue
    addq $40, %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret

# Simple memset for doubles (zeroing)
memset_local:
    xorps %xmm0, %xmm0
    xorl %ecx, %ecx
.Lmemset_loop:
    cmpq %rdx, %rcx
    jge .Lmemset_done
    movsd %xmm0, (%rdi,%rcx,8)
    incq %rcx
    jmp .Lmemset_loop
.Lmemset_done:
    ret

.size bicg, .-bicg
