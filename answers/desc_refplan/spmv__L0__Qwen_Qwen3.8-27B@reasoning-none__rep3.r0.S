    .globl spmv
    .type spmv, @function

spmv:
    # Arguments (System V AMD64 ABI):
    # rdi = nrows
    # rsi = ncols
    # rdx = rowptr
    # rcx = col
    # r8  = val
    # r9  = x
    # [rsp+8] = y

    movq  8(%rsp), %r10        # y

    testq %rdi, %rdi
    jz    .Ldone

.Lrow_loop:
    # rdx points to rowptr[i]
    # Load rowptr[i] and rowptr[i+1]
    movq  (%rdx), %rax         # k = rowptr[i]
    movq  8(%rdx), %rsi        # end = rowptr[i+1]

    # Initialize sum to 0.0
    xorpd %xmm0, %xmm0

    # If k == end, skip inner loop
    cmpq  %rsi, %rax
    je    .Lstore_y

.Linner_loop:
    # rax = k
    # Load col[k]: col is in rcx, index is k
    movq  (%rcx, %rax, 8), %r11   # col[k]

    # Load val[k]: val is in r8
    movsd (%r8, %rax, 8), %xmm1   # val[k]

    # Load x[col[k]]: x is in r9, index is col[k] = r11
    movsd (%r9, %r11, 8), %xmm2   # x[col[k]]

    # Multiply and add
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0

    # k++
    incq  %rax

    # Check k < end
    cmpq  %rsi, %rax
    jl    .Linner_loop

.Lstore_y:
    # Store y[i] = sum
    movsd %xmm0, (%r10)

    # Advance pointers
    addq  $8, %rdx         # rowptr += 8
    addq  $8, %r10         # y += 8

    # rdi--
    decq  %rdi
    jne   .Lrow_loop

.Ldone:
    ret
