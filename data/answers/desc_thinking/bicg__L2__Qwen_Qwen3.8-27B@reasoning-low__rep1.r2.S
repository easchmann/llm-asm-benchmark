    .globl bicg
    .type bicg, @function

bicg:
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15

    mov    %rdi, %rbx       # m
    mov    %rsi, %r12       # n
    mov    %rdx, %r13       # A
    mov    %rcx, %r14       # s
    mov    %r8,  %r15       # q
    # %r9 = p (caller-saved)
    # %r10 = r (caller-saved)

    # --- Zero s[0..m-1] ---
    vxorpd %ymm0, %ymm0, %ymm0
    mov    %rbx, %rsi
    shr    $3, %rsi         # m >> 3
    mov    %r14, %rdx       # rdx = s
.Lzero:
    vmovupd %ymm0, (%rdx)
    add    $64, %rdx
    dec    %rsi
    jne    .Lzero
    mov    %rbx, %rsi
    and    $7, %rsi
    jz     .Lzero_done
.Lzero_tail:
    movq   $0, (%rdx)
    add    $8, %rdx
    dec    %rsi
    jne    .Lzero_tail
.Lzero_done:

    # --- Main loop: for i = 0 .. n-1 ---
    xor    %rax, %rax       # i = 0
.Louter:
    cmp    %r12, %rax
    jge    .Lfinish

    # rdx = &A[i*m]  (row start)
    mov    %rbx, %rdx
    imul   %rax, %rdx       # rdx = i * m
    lea    (%r13, %rdx, 8), %rdx   # rdx = A + i*m*8

    mov    %r9,  %r8        # r8 = p (working ptr)
    mov    %r14, %rcx       # rcx = s (working ptr)

    mov    %rbx, %rsi
    shr    $3, %rsi         # inner loop count = m >> 3

    vxorpd %ymm0, %ymm0, %ymm0  # ymm0 = 0 (dot-product accumulator for q[i])

    # Load r[i] scalar and broadcast
    movsd  (%r10, %rax, 8), %xmm1       # xmm1 = r[i] (scalar, for tail)
    vbroadcastsd (%r10, %rax, 8), %ymm1 # ymm1 = [r[i], r[i], r[i], r[i], r[i], r[i], r[i], r[i]]

.Linner:
    vmovupd (%rdx), %ymm3       # ymm3 = A[row..row+7]
    vmovupd (%r8),  %ymm4       # ymm4 = p[j..j+7]
    vmulpd  %ymm3, %ymm4, %ymm4 # ymm4 = A * p
    vaddpd  %ymm4, %ymm0, %ymm0 # q_acc += A * p

    vmulpd  %ymm3, %ymm1, %ymm5 # ymm5 = A * r[i]
    vmovupd (%rcx), %ymm6        # ymm6 = s[j..j+7]
    vaddpd  %ymm5, %ymm6, %ymm6  # s += A * r[i]
    vmovupd %ymm6, (%rcx)        # store s

    add    $64, %rdx
    add    $64, %r8
    add    $64, %rcx
    dec    %rsi
    jne    .Linner

    # Horizontal sum of ymm0 → scalar in xmm0 (low double)
    vextractf128 $1, %ymm0, %xmm2
    vaddpd %xmm2, %xmm0, %xmm0     # [w, x, y, z]
    vpshufd $0x4E, %xmm0, %xmm2    # [y, z, w, x]
    vaddpd %xmm2, %xmm0, %xmm0     # [w+y, x+z, w+y, x+z]
    vpshufd $0x55, %xmm0, %xmm2    # [x+z, w+y, x+z, w+y]
    vaddpd %xmm2, %xmm0, %xmm0     # [total, total, total, total]

    # Scalar tail (m & 7 remaining elements)
    mov    %rbx, %rsi
    and    $7, %rsi
    jz     .Lstore_q
.Ltail:
    movsd  (%rdx), %xmm3            # xmm3 = A[i][j]
    movsd  (%r8), %xmm4             # xmm4 = p[j]
    vmulsd %xmm3, %xmm4, %xmm4     # xmm4 = A[i][j] * p[j]
    vaddsd %xmm4, %xmm0, %xmm0     # q_acc += A[i][j] * p[j]
    vmulsd %xmm3, %xmm1, %xmm5     # xmm5 = A[i][j] * r[i]
    vaddsd (%rcx), %xmm5, %xmm5     # xmm5 = s[j] + A[i][j]*r[i]
    movsd  %xmm5, (%rcx)           # s[j] = xmm5
    add    $8, %rdx
    add    $8, %r8
    add    $8, %rcx
    dec    %rsi
    jne    .Ltail

.Lstore_q:
    movsd  %xmm0, (%r15, %rax, 8)   # q[i] = accumulated value

    inc    %rax
    jmp    .Louter

.Lfinish:
    vzeroupper
    pop    %r15
    pop    %r14
    pop    %r13
    pop    %r12
    pop    %rbx
    ret

    .size bicg, .-bicg
