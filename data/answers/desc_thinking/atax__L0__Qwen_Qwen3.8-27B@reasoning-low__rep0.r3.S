    .globl atax
    .text
    .type atax, @function

atax:
    pushq %rbp
    pushq %rbx
    pushq %r11
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    movq %rdi, %r14        # r14 = m
    movq %rsi, %r13        # r13 = n
    movq %rdx, %r12        # r12 = A
    movq %rcx, %r15        # r15 = x
                            # r8 = y, r9 = tmp

    # Row stride in bytes = n * 8
    movq %r13, %r11
    shlq $3, %r11          # r11 = n << 3

    # ===== Zero y[0..n-1] =====
    vpxor %ymm0, %ymm0, %ymm0
    leaq 0(%r8), %rax
    movq %r13, %rcx
    shrq $2, %rcx
    jz .Lzero_tail
.Lzero_loop:
    vmovups %ymm0, 0(%rax)
    addq $32, %rax
    decq %rcx
    jne .Lzero_loop
.Lzero_tail:
    movq %r13, %rcx
    andq $3, %rcx
    jz .Lzero_done
.Lzero_tail_loop:
    vmovsd %xmm0, 0(%rax)
    addq $8, %rax
    decq %rcx
    jnz .Lzero_tail_loop
.Lzero_done:

    # ===== Phase 1: tmp[i] = dot(A[i], x) for i = 0..m-1 =====
    leaq 0(%r12), %rbx     # rbx = current row pointer
    movq $0, %rcx          # rcx = i

.Lp1_outer:
    cmpq %r14, %rcx
    je .Lp1_done

    vpxor %ymm0, %ymm0, %ymm0     # vector accumulator (4 doubles)
    vxorpd %xmm5, %xmm5, %xmm5    # scalar remainder accumulator

    leaq 0(%rbx), %rdx            # rdx = A[i]
    leaq 0(%r15), %rsi            # rsi = x
    movq %r13, %rax
    shrq $2, %rax                 # rax = n/4

.Lp1_inner:
    jz .Lp1_rem
    vmovups 0(%rdx), %ymm1
    vmulpd  0(%rsi), %ymm1, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    addq $32, %rdx
    addq $32, %rsi
    decq %rax
    jmp .Lp1_inner

.Lp1_rem:
    movq %r13, %rax
    andq $3, %rax
    jz .Lp1_reduce
.Lp1_rem_loop:
    vmovsd 0(%rdx), %xmm1
    vmulsd 0(%rsi), %xmm1, %xmm1
    vaddsd %xmm1, %xmm5, %xmm5
    addq $8, %rdx
    addq $8, %rsi
    decq %rax
    jnz .Lp1_rem_loop

.Lp1_reduce:
    # Reduce ymm0 = [d0, d1, d2, d3] to scalar sum
    vextractf128 $1, %ymm0, %xmm2
    vaddpd %xmm2, %xmm0, %xmm0
    # xmm0 = [d0+d2, d1+d3]
    vhaddpd %xmm0, %xmm0, %xmm0
    # xmm0 = [d0+d1+d2+d3, d0+d1+d2+d3]
    vaddsd  %xmm5, %xmm0, %xmm0
    vmovsd  %xmm0, 0(%r9, %rcx, 8)

    addq %r11, %rbx
    incq %rcx
    jmp .Lp1_outer
.Lp1_done:

    # ===== Phase 2: y[j] += A[i][j] * tmp[i] for all i, j =====
    leaq 0(%r12), %rbx     # rbx = current row pointer
    movq $0, %rcx          # rcx = i

.Lp2_outer:
    cmpq %r14, %rcx
    je .Lp2_done

    vmovsd     0(%r9, %rcx, 8), %xmm1
    vbroadcastsd %xmm1, %ymm1      # ymm1 = [t, t, t, t]

    leaq 0(%rbx), %rdx             # rdx = A row
    leaq 0(%r8),  %rax             # rax = y
    movq %r13, %rsi
    shrq $2, %rsi                  # rsi = n/4

.Lp2_inner:
    jz .Lp2_rem
    vmovups 0(%rdx), %ymm2
    vmulpd  %ymm1, %ymm2, %ymm2
    vaddpd  0(%rax), %ymm2, %ymm2
    vmovups %ymm2, 0(%rax)
    addq $32, %rdx
    addq $32, %rax
    decq %rsi
    jmp .Lp2_inner

.Lp2_rem:
    movq %r13, %rsi
    andq $3, %rsi
    jz .Lp2_next
.Lp2_rem_loop:
    vmovsd 0(%rdx), %xmm2
    vmulpd %xmm1, %xmm2, %xmm2
    vaddpd 0(%rax), %xmm2, %xmm2
    vmovsd %xmm2, 0(%rax)
    addq $8, %rdx
    addq $8, %rax
    decq %rsi
    jnz .Lp2_rem_loop
.Lp2_next:

    addq %r11, %rbx
    incq %rcx
    jmp .Lp2_outer
.Lp2_done:

    # ===== Epilogue =====
    vzeroupper
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %r11
    popq %rbx
    popq %rbp
    ret

    .size atax, .-atax
