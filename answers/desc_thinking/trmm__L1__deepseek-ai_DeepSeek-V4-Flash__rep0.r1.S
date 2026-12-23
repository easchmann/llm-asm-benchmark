    .text
    .globl trmm
trmm:
    # Save callee-saved registers
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Arguments:
    # rdi = m, rsi = n, xmm0 = alpha, rdx = A, rcx = B

    movq    %rdi, %r12          # m
    movq    %rsi, %r13          # n
    movsd   %xmm0, %xmm14       # alpha
    movq    %rdx, %r14          # A
    movq    %rcx, %r15          # B

    # Loop over rows i (r8) from 0 to m-1
    xorl    %r8d, %r8d          # i = 0
.Lrow_loop:
    cmpq    %r12, %r8
    jge     .Ldone

    # Loop over columns j (r9) from 0 to n-1
    xorl    %r9d, %r9d          # j = 0
.Lcol_loop:
    cmpq    %r13, %r9
    jge     .Lnext_row

    # Compute B[i,j] = alpha * (B[i,j] + sum_{k=i+1}^{m-1} A[k,i]*B[k,j])
    # We'll accumulate sum in xmm0

    # B[i,j] address = B + (i*n + j)*8
    movq    %r15, %rax
    imulq   %r13, %r8           # r8 = i*n (temporarily; we need i later)
    movq    %r8, %r10           # save i*n in r10
    addq    %r9, %r10           # r10 = i*n + j
    leaq    (%rax,%r10,8), %r11 # r11 = &B[i,j]
    movsd   (%r11), %xmm0       # sum = B[i,j]

    # Restore i in rcx (keep r8 free for i*n)
    movq    %r8, %rcx           # rcx = i  (save i across k loop)
    
    # k = i+1, start loop
    leaq    1(%rcx), %rbx       # rbx = k = i+1
.Lk_loop:
    cmpq    %r12, %rbx
    jge     .Lstore

    # Compute A[k,i] = A + (k*m + i)*8
    movq    %r14, %rax
    movq    %rbx, %r10          # copy k
    imulq   %r12, %r10          # r10 = k*m
    addq    %rcx, %r10          # r10 = k*m + i
    movsd   (%rax,%r10,8), %xmm1 # xmm1 = A[k,i]

    # Compute B[k,j] = B + (k*n + j)*8
    movq    %r15, %rax
    movq    %rbx, %r10          # copy k
    imulq   %r13, %r10          # r10 = k*n
    addq    %r9, %r10           # r10 = k*n + j
    movsd   (%rax,%r10,8), %xmm2 # xmm2 = B[k,j]

    # Update sum
    mulsd   %xmm1, %xmm2        # xmm2 = A[k,i]*B[k,j]
    addsd   %xmm2, %xmm0        # sum += that

    incq    %rbx                # k++
    jmp     .Lk_loop

.Lstore:
    # Multiply by alpha and store
    mulsd   %xmm14, %xmm0       # xmm0 = alpha * sum
    movsd   %xmm0, (%r11)       # store to B[i,j]

    # Restore i (we modified r8) and increment j
    movq    %rcx, %r8           # restore i
    incq    %r9                 # j++
    jmp     .Lcol_loop

.Lnext_row:
    incq    %r8                 # i++
    jmp     .Lrow_loop

.Ldone:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
