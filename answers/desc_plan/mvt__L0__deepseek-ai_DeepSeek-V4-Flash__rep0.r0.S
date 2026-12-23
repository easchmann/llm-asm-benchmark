.globl mvt
mvt:
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    movq %rdi, %rbx               # rbx = n
    movq %rdi, %r12
    shlq $3, %r12                 # r12 = n * 8 (row stride in bytes)

    # ---- first loop: x1[i] += sum_j A[i*n+j] * y_1[j] ----
    # rsi = x1, rcx = y_1, r9 = A
    movq %r9, %r13                # r13 = row pointer, initially A
    xorq %r14, %r14               # i = 0

.L1_outer:
    cmpq %rbx, %r14
    jge .L1_done

    # pointer setup for inner loop
    movq %rcx, %r15               # r15 = y_1
    movq %r13, %r10               # r10 = row pointer copy
    xorq %r11, %r11               # j = 0

    vxorpd %ymm0, %ymm0, %ymm0    # accumulator = 0

    # vector loop (8 doubles at a time)
.L1_vec:
    leaq 8(%r11), %rax
    cmpq %rbx, %rax
    jg .L1_vec_done

    vmovupd (%r10), %ymm1         # A[i*n+j .. j+7]
    vmovupd (%r15), %ymm2         # y_1[j .. j+7]
    vfmadd231pd %ymm1, %ymm2, %ymm0

    addq $64, %r10
    addq $64, %r15
    addq $8, %r11
    cmpq %rbx, %r11
    jl .L1_vec
.L1_vec_done:

    # SSE2 remainder (4 doubles)
    leaq 4(%r11), %rax
    cmpq %rbx, %rax
    jg .L1_rem_skip_sse

    vmovupd (%r10), %xmm1
    vmovupd (%r15), %xmm2
    vfmadd231pd %xmm1, %xmm2, %xmm0

    addq $32, %r10
    addq $32, %r15
    addq $4, %r11
.L1_rem_skip_sse:

    # scalar remainder
    cmpq %rbx, %r11
    jge .L1_accumulate

.L1_scalar:
    movsd (%r10), %xmm1           # A scalar
    movsd (%r15), %xmm2           # y scalar
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0

    addq $8, %r10
    addq $8, %r15
    incq %r11
    cmpq %rbx, %r11
    jl .L1_scalar

.L1_accumulate:
    # horizontal sum of ymm0 -> xmm0
    vextractf128 $1, %ymm0, %xmm1
    addpd %xmm1, %xmm0
    vpermilpd $1, %xmm0, %xmm1
    addpd %xmm1, %xmm0
    vpermilpd $0, %xmm0, %xmm1    # low qword
    movq %xmm1, %rax
    vpermilpd $1, %xmm0, %xmm1
    movq %xmm1, %rcx
    addsd %xmm1, %xmm0            # unnecessary but safe

    # now xmm0[0] holds sum -> add to x1[i]
    movsd (%rsi), %xmm1
    addsd %xmm1, %xmm0
    movsd %xmm0, (%rsi)

    # advance pointers for next i
    addq $8, %rsi                 # x1++
    addq %r12, %r13               # row pointer += n*8
    incq %r14
    jmp .L1_outer

.L1_done:

    # ---- second loop: x2[i] += sum_j A[j*n+i] * y_2[j] ----
    # rdx = x2, r8 = y_2, r9 = A, r12 = row stride
    xorq %r14, %r14               # i = 0

.L2_outer:
    cmpq %rbx, %r14
    jge .L2_done

    # column pointer = A + i*8
    movq %r9, %r10
    movq %r14, %rax
    shlq $3, %rax
    addq %rax, %r10               # r10 = A + i*8

    movq %r8, %r15                # r15 = y_2 pointer
    xorq %r11, %r11               # j = 0
    xorpd %xmm0, %xmm0            # sum = 0

.L2_inner:
    cmpq %rbx, %r11
    jge .L2_accumulate

    movsd (%r10), %xmm1           # A[j*n+i]
    movsd (%r15), %xmm2           # y_2[j]
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0

    addq %r12, %r10               # jump n*8 bytes to next row
    addq $8, %r15                 # y_2++
    incq %r11
    jmp .L2_inner

.L2_accumulate:
    movsd (%rdx), %xmm1           # x2[i]
    addsd %xmm1, %xmm0
    movsd %xmm0, (%rdx)

    addq $8, %rdx                 # x2++
    incq %r14
    jmp .L2_outer

.L2_done:

    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    ret
