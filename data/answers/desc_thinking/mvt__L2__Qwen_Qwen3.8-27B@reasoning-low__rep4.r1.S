    .globl mvt
    .text
    .type mvt, @function

mvt:
    pushq %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    pushq %r10
    pushq %r11

    # Save arguments into callee-saved / available registers
    movq  %rdi, %r14       # r14 = n
    movq  %rsi, %r15       # r15 = x1
    movq  %rdx, %r13       # r13 = x2
    movq  %rcx, %rbx       # rbx = y_1
    movq  %r8,  %r10       # r10 = y_2
    movq  %r9,  %r12       # r12 = A

    # ================================================================
    # x1[i] += dot(A[i,:], y_1)   for i = 0..n-1
    # ================================================================
    xorq  %r11, %r11           # i = 0
.Lx1_outer:
    cmpq  %r11, %r14
    jge   .Lx1_done

    # rax = &A[i*n]
    movq  %r11, %rax
    imulq %r14, %rax           # rax = i * n
    leaq  (%r12, %rax, 8), %rax

    # Accumulators
    vxorps %ymm0, %ymm0, %ymm0  # vector acc = 0
    xorpd  %xmm1, %xmm1          # scalar tail acc = 0

    # Pointers for inner loop
    movq  %rbx, %rdx             # rdx = &y_1[0]

    # Main inner loop: 4 doubles per iteration
    movq  %r14, %rcx
    shrq  $2, %rcx               # rcx = n >> 2

.Lx1_inner:
    jbe   .Lx1_inner_done
    vmovupd (%rdx), %ymm2
    vmulpd  (%rax), %ymm2, %ymm2  # ymm2 = A_row[j..j+3] * y_1[j..j+3]
    vaddpd  %ymm2, %ymm0, %ymm0   # acc += product
    addq    $32, %rax
    addq    $32, %rdx
    decq    %rcx
    jmp     .Lx1_inner

.Lx1_inner_done:
    # Tail: n % 4 remaining elements
    movq  %r14, %rcx
    andq  $3, %rcx
.Lx1_tail:
    jz    .Lx1_sum
    movsd (%rdx), %xmm2
    mulsd (%rax), %xmm2
    addsd %xmm2, %xmm1
    addq  $8, %rax
    addq  $8, %rdx
    decq  %rcx
    jmp   .Lx1_tail

.Lx1_sum:
    # Horizontal sum of ymm0, then add scalar tail
    vextractf128 $1, %ymm0, %xmm2
    addpd   %xmm2, %xmm0
    shufpd  $1, %xmm0, %xmm2
    addsd   %xmm2, %xmm0
    addsd   %xmm1, %xmm0

    # x1[i] += dot product
    addsd   (%r15, %r11, 8), %xmm0
    movsd   %xmm0, (%r15, %r11, 8)

    incq    %r11
    jmp     .Lx1_outer

.Lx1_done:

    # ================================================================
    # x2[i] += sum_j A[j*n+i] * y_2[j]   (i.e. x2 += A^T * y_2)
    # Restructured for coalesced access:
    #   for j = 0..n-1:
    #     for i = 0..n-1:
    #       x2[i] += y_2[j] * A[j*n + i]
    # ================================================================
    xorq  %r11, %r11           # j = 0
.Lx2_outer:
    cmpq  %r11, %r14
    jge   .Lx2_done

    # Broadcast y_2[j] into ymm0
    movsd  (%r10, %r11, 8), %xmm0
    vbroadcastsd %xmm0, %ymm0

    # rax = &A[j*n]
    movq  %r11, %rax
    imulq %r14, %rax
    leaq  (%r12, %rax, 8), %rax

    # rdx = x2
    movq  %r13, %rdx

    # Inner loop: 4 doubles per iteration
    movq  %r14, %rcx
    shrq  $2, %rcx

.Lx2_inner:
    jbe   .Lx2_inner_done
    vmovupd (%rdx), %ymm1          # ymm1 = x2[i..i+3]
    vmulpd  (%rax), %ymm0, %ymm2  # ymm2 = A[j*n+i..i+3] * y2j
    vaddpd  %ymm2, %ymm1, %ymm1   # x2[i..i+3] += ymm2
    vmovupd %ymm1, (%rdx)          # store back
    addq    $32, %rax
    addq    $32, %rdx
    decq    %rcx
    jmp     .Lx2_inner

.Lx2_inner_done:
    # Tail: n % 4 remaining elements
    movq  %r14, %rcx
    andq  $3, %rcx
.Lx2_tail:
    jz    .Lx2_next
    movsd (%rax), %xmm2
    mulsd %xmm0, %xmm2
    movsd (%rdx), %xmm3
    addsd %xmm2, %xmm3
    movsd %xmm3, (%rdx)
    addq  $8, %rax
    addq  $8, %rdx
    decq  %rcx
    jmp   .Lx2_tail

.Lx2_next:
    incq  %r11
    jmp   .Lx2_outer

.Lx2_done:

    vzeroupper

    popq  %r11
    popq  %r10
    popq  %r15
    popq  %r14
    popq  %r13
    popq  %r12
    popq  %rbx
    popq  %rbp
    ret

    .size mvt, .-mvt
