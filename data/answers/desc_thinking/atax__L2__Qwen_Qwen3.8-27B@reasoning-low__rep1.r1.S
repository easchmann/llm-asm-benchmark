    .text
    .globl atax
    .type atax, @function

atax:
    push %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    push %r10
    push %r11

    movq %rdi, %rbx     # rbx = m
    movq %rsi, %r12     # r12 = n
    movq %rdx, %r13     # r13 = A
    movq %rcx, %r14     # r14 = x
    movq %r8,  %r15     # r15 = y
    # r9 = tmp (volatile, safe to use without saving since no calls)

    # =========================================================
    # Phase 1: tmp = A * x
    #   tmp[i] = sum_{j=0}^{n-1} A[i*n + j] * x[j]
    # =========================================================

    xorq %r10, %r10           # r10 = i (row index)

.p1_outer:
    cmpq %rbx, %r10
    je .p1_done

    # rsi = &A[i*n]
    movq %r12, %rax
    imulq %r10, %rax
    leaq 0(%r13,%rax,8), %rsi

    vxorps %ymm0, %ymm0, %ymm0   # SIMD accumulator

    movq %r14, %rdi           # rdi = x pointer
    movq %r12, %rcx           # rcx = n (remaining elements)

.p1_inner:
    cmpq $4, %rcx
    jl .p1_tail
    vmovupd 0(%rsi), %ymm1
    vmovupd 0(%rdi), %ymm2
    vmulpd  %ymm2, %ymm1, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    addq $32, %rsi
    addq $32, %rdi
    subq $4,  %rcx
    jmp .p1_inner

.p1_tail:
    testq %rcx, %rcx
    je .p1_horiz
.p1_tail_loop:
    testq %rcx, %rcx
    je .p1_horiz
    movsd   0(%rsi), %xmm1
    movsd   0(%rdi), %xmm2
    mulsd   %xmm2,   %xmm1
    addsd   %xmm1,   %xmm0
    addq $8, %rsi
    addq $8, %rdi
    decq %rcx
    jmp .p1_tail_loop

.p1_horiz:
    # Horizontal sum of ymm0 = [a, b, c, d]
    vextractf128 $1, %ymm0, %xmm1   # xmm1 = [c, d]
    vaddpd %xmm1, %xmm0, %xmm0     # xmm0 = [a+c, b+d]
    movapd %xmm0, %xmm1
    shufpd $1, %xmm0, %xmm1        # xmm1 = [b+d, a+c]
    vaddpd %xmm1, %xmm0, %xmm0     # xmm0[0] = a+b+c+d

    movsd %xmm0, 0(%r9,%r10,8)    # tmp[i] = dot product

    incq %r10
    jmp .p1_outer

.p1_done:

    # =========================================================
    # Phase 2: y = A^T * tmp
    #   y[j] = sum_{i=0}^{m-1} A[i*n + j] * tmp[i]
    #   Process 4 columns at a time with SIMD
    # =========================================================

    xorq %r10, %r10           # r10 = j (column group start)

.p2_outer:
    cmpq %r12, %r10
    jge .p2_done

    movq %r12, %rax
    subq %r10, %rax           # rax = n - j (columns remaining)

    vxorps %ymm0, %ymm0, %ymm0

    cmpq $4, %rax
    jl .p2_tail

    # --- SIMD: process 4 columns at once ---
    # rsi = &A[0*n + r10] = A + r10*8
    movq %r10, %rax
    salq $3, %rax
    leaq 0(%r13,%rax), %rsi

    # r11 = stride = n*8
    movq %r12, %rax
    salq $3, %rax
    movq %rax, %r11

    xorq %rcx, %rcx           # rcx = i (row counter)

.p2_inner:
    cmpq %rbx, %rcx
    je .p2_store4
    vmovupd 0(%rsi), %ymm1    # A[i*n+r10 .. i*n+r10+3]
    movsd   0(%r9,%rcx,8), %xmm2   # tmp[i]
    vbroadcastsd %xmm2, %ymm2       # broadcast tmp[i] to all 4 lanes
    vmulpd  %ymm2, %ymm1, %ymm1    # multiply
    vaddpd  %ymm1, %ymm0, %ymm0
    addq %r11, %rsi
    incq %rcx
    jmp .p2_inner

.p2_store4:
    vmovupd %ymm0, 0(%r15,%r10,8)  # y[j..j+3]
    addq $4, %r10
    jmp .p2_outer

    # --- Tail: handle 1-3 remaining columns with scalar ---
.p2_tail:
.p2_tail_col:
    # y[r10] = sum_i A[i*n + r10] * tmp[i]
    xorpd %xmm0, %xmm0       # scalar accumulator

    movq %r10, %rax
    salq $3, %rax
    leaq 0(%r13,%rax), %rsi   # rsi = &A[0*n + r10]

    movq %r12, %rax
    salq $3, %rax             # rax = n*8 (stride)

    xorq %rcx, %rcx           # rcx = i

.p2_tail_inner:
    cmpq %rbx, %rcx
    je .p2_tail_store
    movsd   0(%rsi), %xmm1
    movsd   0(%r9,%rcx,8), %xmm2
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0
    addq %rax, %rsi
    incq %rcx
    jmp .p2_tail_inner

.p2_tail_store:
    movsd %xmm0, 0(%r15,%r10,8)
    incq %r10
    cmpq %r12, %r10
    jl .p2_tail_col

.p2_done:
    pop %r11
    pop %r10
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret

    .size atax, .-atax
