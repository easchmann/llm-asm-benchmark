    .text
    .globl atax
    .type atax, @function

atax:
    # Arguments:
    # rdi = m, rsi = n, rdx = A, rcx = x, r8 = y, r9 = tmp

    push    %rbx
    push    %rbp
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    subq    $8, %rsp          # align stack

    movq    %rdi, %r10        # r10 = m
    movq    %rsi, %r11        # r11 = n
    movq    %rdx, %r12        # r12 = A
    movq    %rcx, %r13        # r13 = x
    movq    %r8, %r14         # r14 = y
    movq    %r9, %r15         # r15 = tmp

    # Step 1: tmp = A * x  (result has m elements)
    xorq    %rbx, %rbx        # i = 0 (row index)
.Louter_loop:
    cmpq    %r10, %rbx
    jge     .Louter_done

    vxorpd  %ymm0, %ymm0, %ymm0    # sum = 0 (doubles)
    xorq    %rbp, %rbp             # j = 0 (column index)

    # Inner loop: accumulate sum for this row
.Linner_loop:
    cmpq    %r11, %rbp
    jge     .Linner_done

    # Load A[i,n+j] and x[j]
    leaq    (%r12,%rbp,8), %rax    # A + j*8
    movq    %rax, %rcx
    imulq   %r11, %rbx, %rdx       # rdx = i*n
    addq    %rdx, %rcx             # rcx = A + (i*n+j)*8 = address of A[i,j]
    vmovsd  (%rcx), %xmm1          # load double from A[i,j]
    vmovsd  (%r13,%rbp,8), %xmm2   # load x[j]
    vfmadd231sd %xmm1, %xmm2, %xmm0 # sum += A[i,j]*x[j]

    incq    %rbp
    jmp     .Linner_loop

.Linner_done:
    # Store sum to tmp[i]
    vmovsd  %xmm0, (%r15,%rbx,8)
    incq    %rbx
    jmp     .Louter_loop

.Louter_done:

    # Step 2: y = A^T * tmp  (result has n elements)
    xorq    %rbx, %rbx        # i = 0 (now index into y)
.Louter2:
    cmpq    %r11, %rbx
    jge     .Ldone

    vxorpd  %ymm0, %ymm0, %ymm0    # sum = 0
    xorq    %rbp, %rbp             # j = 0 (row of A)

.Linner2:
    cmpq    %r10, %rbp
    jge     .Linner2_done

    # Load A[j,i] and tmp[j]
    # A[j* n + i] = A + (j*n + i)*8
    imulq   %r11, %rbp, %rdx       # rdx = j*n
    addq    %rbx, %rdx             # rdx = j*n + i
    leaq    (%r12,%rdx,8), %rax    # address of A[j,i]
    vmovsd  (%rax), %xmm1          # load double
    vmovsd  (%r15,%rbp,8), %xmm2   # tmp[j]
    vfmadd231sd %xmm1, %xmm2, %xmm0 # sum += A[j,i]*tmp[j]

    incq    %rbp
    jmp     .Linner2

.Linner2_done:
    # Store sum to y[i]
    vmovsd  %xmm0, (%r14,%rbx,8)
    incq    %rbx
    jmp     .Louter2

.Ldone:
    vzeroupper
    addq    $8, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

    .size atax, .-atax
