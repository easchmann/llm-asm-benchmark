    .globl mvt
    .type mvt, @function

mvt:
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15

    mov %rdi, %r12            # r12 = n
    # rsi = x1, rdx = x2, rcx = y_1, r8 = y_2, r9 = A

    # ===== Part 1: x1[i] += A[i,:] dot y_1 =====
    xor %rbx, %rbx                        # i = 0
.Lp1_outer:
    cmp %rbx, %r12
    jge .Lp1_done

    # r14 = &A[i*n]
    mov %rbx, %r13
    imul %r12, %r13                       # r13 = i * n
    lea (%r9, %r13, 8), %r14             # r14 = &A[i*n]

    mov %rcx, %r15                        # r15 = y_1 pointer

    vxorps %ymm0, %ymm0, %ymm0           # accumulator = 0

    # Vector part: n/4 iterations of 4 doubles
    mov %r12, %rax
    shr $2, %rax                          # rax = n/4
.Lp1_vec:
    test %rax, %rax
    je .Lp1_tail
    vmovupd (%r14), %ymm1
    vmulpd (%r15), %ymm1, %ymm1
    vaddpd %ymm1, %ymm0, %ymm0
    add $32, %r14
    add $32, %r15
    dec %rax
    jmp .Lp1_vec

.Lp1_tail:
    # Handle n%4 remaining elements (scalar)
    mov %r12, %rax
    and $3, %rax
.Lp1_tail_loop:
    test %rax, %rax
    je .Lp1_hsum
    vmovsd (%r14), %xmm1
    vmulsd (%r15), %xmm1, %xmm1
    vaddsd %xmm1, %xmm0, %xmm0
    add $8, %r14
    add $8, %r15
    dec %rax
    jmp .Lp1_tail_loop

.Lp1_hsum:
    # Horizontal sum of ymm0 = [d0, d1, d2, d3]
    vextractf128 $1, %ymm0, %xmm1         # xmm1 = [d2, d3]
    vhaddpd %xmm0, %xmm1, %xmm0          # xmm0 = [d0+d1, d2+d3]
    movhlps %xmm0, %xmm1                 # xmm1 = [d2+d3]
    vaddsd %xmm1, %xmm0, %xmm0           # xmm0 = total sum

    # x1[i] += sum
    vaddsd (%rsi), %xmm0, %xmm0
    vmovsd %xmm0, (%rsi)

    add $8, %rsi
    inc %rbx
    jmp .Lp1_outer
.Lp1_done:

    # ===== Part 2: x2[i] += A[:,i] dot y_2 =====
    # Main loop: process 4 columns at a time
    mov %r12, %rax
    and $-4, %rax                         # rax = (n/4)*4

    xor %rbx, %rbx                        # i = 0
.Lp2_main:
    cmp %rbx, %rax
    jge .Lp2_tail_start

    vxorps %ymm0, %ymm0, %ymm0

    xor %r13, %r13                        # j = 0
.Lp2_main_inner:
    cmp %r13, %r12
    jge .Lp2_main_store

    # &A[j*n + i]
    mov %r13, %r14
    imul %r12, %r14                       # r14 = j * n
    add %rbx, %r14                        # r14 = j * n + i
    lea (%r9, %r14, 8), %r14             # r14 = &A[j*n+i]

    vmovupd (%r14), %ymm1
    vmovsd (%r8, %r13, 8), %xmm2
    vbroadcastsd %xmm2, %ymm2
    vmulpd %ymm2, %ymm1, %ymm1
    vaddpd %ymm1, %ymm0, %ymm0

    inc %r13
    jmp .Lp2_main_inner

.Lp2_main_store:
    lea (%rdx, %rbx, 8), %r14
    vmovupd (%r14), %ymm1
    vaddpd %ymm0, %ymm1, %ymm1
    vmovupd %ymm1, (%r14)

    add $4, %rbx
    jmp .Lp2_main

.Lp2_tail_start:
    # Tail: remaining columns (0 to 3)
.Lp2_tail:
    cmp %rbx, %r12
    jge .Lp2_done

    vxorps %xmm0, %xmm0, %xmm0

    xor %r13, %r13                        # j = 0
.Lp2_tail_inner:
    cmp %r13, %r12
    jge .Lp2_tail_store

    # &A[j*n + i]
    mov %r13, %r14
    imul %r12, %r14
    add %rbx, %r14
    lea (%r9, %r14, 8), %r14

    vmovsd (%r14), %xmm1
    vmulsd (%r8, %r13, 8), %xmm1, %xmm1
    vaddsd %xmm1, %xmm0, %xmm0

    inc %r13
    jmp .Lp2_tail_inner

.Lp2_tail_store:
    vaddsd (%rdx, %rbx, 8), %xmm0, %xmm0
    vmovsd %xmm0, (%rdx, %rbx, 8)

    inc %rbx
    jmp .Lp2_tail

.Lp2_done:
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    ret

    .size mvt, .-mvt
