    .text
    .globl heat3d
    .type heat3d, @function

    # Constants for 64-bit double-precision constants
    .align 8
.LC0:
    .double 6.0
.LC1:
    .double 0.125

heat3d:
    push   rbp
    push   rbx
    push   r12
    push   r13
    push   r14
    push   r15
    push   r10
    push   r11
    mov    rbp, rsp

    # Arguments: rdi=tsteps, rsi=n, rdx=A, rcx=B
    mov    r12, rdx      # r12 = A
    mov    r13, rcx      # r13 = B
    mov    rbx, rsi      # rbx = n
    mov    r10, rdi      # r10 = tsteps

    # Compute strides in bytes: r14 = n*n*8, r15 = n*8
    mov    r14, rbx
    imul   r14, rbx
    lea    r14, [r14*8]
    mov    r15, rbx
    lea    r15, [r15*8]

    # Prepare YMM constants
    # ymm14 = 6.0
    vmovapd ymm14, [rip + .LC0]
    # ymm15 = 0.125
    vmovapd ymm15, [rip + .LC1]

    # Outer time loop
t_loop:
    # --- Phase 1: A -> B ---
    # i from 1 to n-2
    mov    r11, 1          # i
    cmp    r11, rbx
    jge    phase2

p1_i_loop:
    # j from 1 to n-2
    mov    r9, 1           # j
    cmp    r9, rbx
    jge    .Lp1_i_next

p1_j_loop:
    # Compute offset in bytes for (i, j, 0)
    # index = (i * n + j) * n
    # bytes = ((i * rbx + r9) * rbx) * 8
    mov    rax, r11
    imul   rax, rbx
    add    rax, r9
    imul   rax, rbx
    lea    rax, [rax*8]

    # r8 = A[i][j][0]
    lea    r8,  [r12, rax]
    # rax = B[i][j][0]
    lea    rax, [r13, r8-r12]

    # m = n - 2
    mov    rcx, rbx
    sub    rcx, 2

    # num_full = m / 4, rem = m % 4
    # Use rdx for num_full, rsi for rem
    # But we need to be careful: div r10 uses rdx:rax / r10 -> rax=quot, rdx=rem
    # Let's do:
    # rdx = 0
    # rax = m
    # r10 = 4
    # div r10 -> rax = m/4, rdx = m%4
    # Then: num_full = rax, rem = rdx
    mov    rdx, rcx
    xor    rax, rax       # clear high part for div
    mov    r10, 4
    div    r10            # rax = m/4, rdx = m%4
    mov    rsi, rdx       # rsi = rem
    # rax = num_full_vectors

    # k starts at 1
    mov    rcx, 1          # k

    # Vectorized part
    test   rax, rax
    je     .Lp1_scalar_part

p1_vec_loop:
    # Current k = rcx
    # r11 = A[i][j][k]
    lea    r11, [r8, rcx, 8]

    # Load center (4 doubles)
    vmovupd ymm0, (r11)

    # Load left_k (k-1 to k+2)
    lea    r10, [r11, -8]
    vmovupd ymm1, (r10)

    # Load right_k (k+1 to k+4)
    lea    r10, [r11, 8]
    vmovupd ymm2, (r10)

    # Load up (i+1)
    lea    r10, [r11, r14]
    vmovupd ymm3, (r10)

    # Load down (i-1)
    lea    r10, [r11, -r14]
    vmovupd ymm4, (r10)

    # Load left_j (j-1)
    lea    r10, [r11, -r15]
    vmovupd ymm5, (r10)

    # Load right_j (j+1)
    lea    r10, [r11, r15]
    vmovupd ymm6, (r10)

    # Compute lap = (up + down + left_j + right_j + left_k + right_k) - 6*center
    vaddpd ymm3, ymm4           # up + down
    vaddpd ymm5, ymm6           # left_j + right_j
    vaddpd ymm1, ymm2           # left_k + right_k
    vaddpd ymm3, ymm5           # up+down+left_j+right_j
    vaddpd ymm3, ymm1           # sum of 6 neighbors

    vmulpd ymm4, ymm0, ymm14    # 6 * center
    vsubpd ymm3, ymm4           # lap

    vmulpd ymm3, ymm15          # 0.125 * lap
    vaddpd ymm0, ymm3           # center + 0.125*lap

    # Store to B[i][j][k]
    lea    r10, [rax, rcx, 8]
    vmovupd (r10), ymm0

    # Next k += 4
    add    rcx, 4
    dec    rax
    jne    p1_vec_loop

.Lp1_scalar_part:
    # Process rsi remaining elements starting at k = rcx
    test   rsi, rsi
    je     .Lp1_j_next

p1_scalar_loop:
    # r11 = A[i][j][k]
    lea    r11, [r8, rcx, 8]

    # Load 6 neighbors and center
    movsd  xmm0, (r11)          # center
    movsd  xmm1, 8(r11)         # k+1
    movsd  xmm2, -8(r11)        # k-1
    movsd  xmm3, (r11, r14)     # i+1
    movsd  xmm4, (r11, -r14)    # i-1
    movsd  xmm5, (r11, -r15)    # j-1
    movsd  xmm6, (r11, r15)     # j+1

    # Sum of 6 neighbors
    addsd  xmm3, xmm4
    addsd  xmm5, xmm6
    addsd  xmm1, xmm2
    addsd  xmm3, xmm5
    addsd  xmm3, xmm1

    # 6 * center
    movsd  xmm7, [rip + .LC0]
    mulsd  xmm7, xmm0

    # lap
    subsd  xmm3, xmm7

    # 0.125 * lap
    movsd  xmm8, [rip + .LC1]
    mulsd  xmm8, xmm3

    # result = center + 0.125*lap
    addsd  xmm0, xmm8

    # Store to B[i][j][k]
    lea    r10, [rax, rcx, 8]
    movsd  (r10), xmm0

    inc    rcx
    dec    rsi
    jne    p1_scalar_loop

.Lp1_j_next:
    inc    r9
    cmp    r9, rbx
    jge    .Lp1_i_next
    jmp    p1_j_loop

.Lp1_i_next:
    inc    r11
    cmp    r11, rbx
    jge    phase2
    jmp    p1_i_loop

phase2:
    # --- Phase 2: B -> A ---
    mov    r11, 1          # i
    cmp    r11, rbx
    jge    .Ltime_next

p2_i_loop:
    mov    r9, 1           # j
    cmp    r9, rbx
    jge    .Lp2_i_next

p2_j_loop:
    # Compute offset
    mov    rax, r11
    imul   rax, rbx
    add    rax, r9
    imul   rax, rbx
    lea    rax, [rax*8]

    # r8 = B[i][j][0]
    lea    r8,  [r13, rax]
    # rdi = A[i][j][0]
    lea    rdi, [r12, r8-r13]

    # m = n - 2
    mov    rcx, rbx
    sub    rcx, 2

    # num_full = m / 4, rem = m % 4
    mov    rdx, rcx
    xor    rax, rax
    mov    r10, 4
    div    r10
    mov    rsi, rdx       # rem

    mov    rcx, 1          # k

    test   rax, rax
    je     .Lp2_scalar_part

p2_vec_loop:
    lea    r11, [r8, rcx, 8]

    vmovupd ymm0, (r11)
    lea    r10, [r11, -8]
    vmovupd ymm1, (r10)
    lea    r10, [r11, 8]
    vmovupd ymm2, (r10)
    lea    r10, [r11, r14]
    vmovupd ymm3, (r10)
    lea    r10, [r11, -r14]
    vmovupd ymm4, (r10)
    lea    r10, [r11, -r15]
    vmovupd ymm5, (r10)
    lea    r10, [r11, r15]
    vmovupd ymm6, (r10)

    vaddpd ymm3, ymm4
    vaddpd ymm5, ymm6
    vaddpd ymm1, ymm2
    vaddpd ymm3, ymm5
    vaddpd ymm3, ymm1
    vmulpd ymm4, ymm0, ymm14
    vsubpd ymm3, ymm4
    vmulpd ymm3, ymm15
    vaddpd ymm0, ymm3

    lea    r10, [rdi, rcx, 8]
    vmovupd (r10), ymm0

    add    rcx, 4
    dec    rax
    jne    p2_vec_loop

.Lp2_scalar_part:
    test   rsi, rsi
    je     .Lp2_j_next

p2_scalar_loop:
    lea    r11, [r8, rcx, 8]
    movsd  xmm0, (r11)
    movsd  xmm1, 8(r11)
    movsd  xmm2, -8(r11)
    movsd  xmm3, (r11, r14)
    movsd  xmm4, (r11, -r14)
    movsd  xmm5, (r11, -r15)
    movsd  xmm6, (r11, r15)

    addsd  xmm3, xmm4
    addsd  xmm5, xmm6
    addsd  xmm1, xmm2
    addsd  xmm3, xmm5
    addsd  xmm3, xmm1

    movsd  xmm7, [rip + .LC0]
    mulsd  xmm7, xmm0
    subsd  xmm3, xmm7

    movsd  xmm8, [rip + .LC1]
    mulsd  xmm8, xmm3
    addsd  xmm0, xmm8

    lea    r10, [rdi, rcx, 8]
    movsd  (r10), xmm0

    inc    rcx
    dec    rsi
    jne    p2_scalar_loop

.Lp2_j_next:
    inc    r9
    cmp    r9, rbx
    jge    .Lp2_i_next
    jmp    p2_j_loop

.Lp2_i_next:
    inc    r11
    cmp    r11, rbx
    jge    .Ltime_next
    jmp    p2_i_loop

.Ltime_next:
    dec    r10
    jne    t_loop

    # Epilogue
    pop    r11
    pop    r10
    pop    r15
    pop    r14
    pop    r13
    pop    r12
    pop    rbx
    pop    rbp
    ret

    .size heat3d, .-heat3d
