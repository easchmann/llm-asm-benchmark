    .text
    .globl bicg
    .type bicg, @function

bicg:
    # Arguments on entry:
    #   rdi = m, rsi = n, rdx = A, rcx = s, r8 = q, r9 = p
    #   7th arg (r) is at 8(%rsp)
    mov 8(%rsp), %r10        # temporarily hold pointer r (before stack shifts)

    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15

    mov %rdx, %r15           # r15 = A (will be advanced as row pointer)
    mov %rcx, %rbx           # rbx = s (constant base)
    mov %r8,  %r12           # r12 = q (will be advanced)
    mov %r9,  %r13           # r13 = p (constant base)
    mov %r10, %r14           # r14 = r (will be advanced)

    mov %rdi, %r9
    shl $3, %r9               # r9 = m * 8  (row stride in bytes)

    mov %rdi, %r10
    and $-4, %r10              # r10 = m rounded down to multiple of 4

    # ---- zero s[0..m-1] ----
    vxorpd %ymm0, %ymm0, %ymm0
    xor %rcx, %rcx
.Lzero_vec_loop:
    cmp %r10, %rcx
    jge .Lzero_rem_loop
    vmovupd %ymm0, (%rbx, %rcx, 8)
    add $4, %rcx
    jmp .Lzero_vec_loop
.Lzero_rem_loop:
    cmp %rdi, %rcx
    jge .Lzero_done
    movq $0, (%rbx, %rcx, 8)
    inc %rcx
    jmp .Lzero_rem_loop
.Lzero_done:

    # ---- outer loop over i = 0..n-1 ----
    xor %rax, %rax
.Louter_loop:
    cmp %rsi, %rax
    jge .Louter_done

    vxorpd %ymm5, %ymm5, %ymm5     # vector accumulator for q[i]
    vxorpd %xmm8, %xmm8, %xmm8     # scalar accumulator for q[i]

    vbroadcastsd (%r14), %ymm6     # broadcast r[i]

    xor %rcx, %rcx                 # j = 0
.Linner_vec_loop:
    cmp %r10, %rcx
    jge .Linner_vec_done
    vmovupd (%r15, %rcx, 8), %ymm0     # A[i*m + j .. j+3]
    vmovupd (%rbx, %rcx, 8), %ymm2     # s[j .. j+3]
    vmulpd  %ymm6, %ymm0, %ymm3        # r_i * A
    vaddpd  %ymm2, %ymm3, %ymm2        # s_old + r_i*A
    vmovupd %ymm2, (%rbx, %rcx, 8)     # store s
    vmovupd (%r13, %rcx, 8), %ymm4     # p[j .. j+3]
    vmulpd  %ymm0, %ymm4, %ymm4        # A * p
    vaddpd  %ymm5, %ymm4, %ymm5        # accumulate q
    add $4, %rcx
    jmp .Linner_vec_loop
.Linner_vec_done:

    # horizontal reduce ymm5 (4 lanes) into xmm8
    vextractf128 $1, %ymm5, %xmm7
    vaddpd %xmm5, %xmm7, %xmm5
    vhaddpd %xmm5, %xmm5, %xmm5
    vaddsd %xmm8, %xmm5, %xmm8

.Linner_rem_loop:
    cmp %rdi, %rcx
    jge .Linner_rem_done
    movsd (%r15, %rcx, 8), %xmm0      # A[i*m+j]
    movsd (%rbx, %rcx, 8), %xmm2      # s[j]
    vmulsd %xmm0, %xmm6, %xmm3         # r_i * A
    vaddsd %xmm3, %xmm2, %xmm2         # s_old + r_i*A
    movsd %xmm2, (%rbx, %rcx, 8)
    movsd (%r13, %rcx, 8), %xmm4      # p[j]
    vmulsd %xmm0, %xmm4, %xmm4         # A * p
    vaddsd %xmm4, %xmm8, %xmm8         # q accumulator += A*p
    inc %rcx
    jmp .Linner_rem_loop
.Linner_rem_done:

    movsd %xmm8, (%r12)       # q[i] = accumulator
    add $8, %r12
    add $8, %r14
    add %r9, %r15
    inc %rax
    jmp .Louter_loop
.Louter_done:

    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    ret

    .size bicg, . - bicg
