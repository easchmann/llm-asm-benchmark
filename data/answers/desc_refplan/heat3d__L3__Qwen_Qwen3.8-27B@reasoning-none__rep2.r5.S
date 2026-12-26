    .text
    .globl heat3d
    .p2align 4

heat3d:
    push    %rbx
    push    %rbp
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    # rdi = tsteps, rsi = n, rdx = A, rcx = B

    # r15 = 2 * tsteps (half-steps remaining)
    mov     %rdi, %r15
    shl     $1, %r15

    # r14 = 8 * n * n (bytes per i-plane)
    mov     %rsi, %rax
    imul    %rsi, %rax
    shl     $3, %rax
    mov     %rax, %r14

    # rbx = 8 * n (bytes per j-line within a plane)
    mov     %rsi, %rbx
    shl     $3, %rbx

    # Load 0.125 into ymm15
    movsd   .Lconst_0125(%rip), %xmm0
    vbroadcastsd %xmm0, %ymm15

    # r13 = n - 1 (loop end exclusive for i, j)
    lea     -1(%rsi), %r13

.Lhalf_step:
    test    %r15, %r15
    jz      .Ldone

    # i loop: i = 1 to n-2
    mov     $1, %r8

.Li_loop:
    cmp     %r13, %r8
    jge     .Lnext_half

    # Compute offset for (i, j, 0) base: 8*n*n*i
    mov     %r8, %rax
    imul    %r14, %rax
    mov     %rax, %r10           # r10 = 8*n*n*i (saved for j loop)

    # j loop: j = 1 to n-2
    mov     $1, %r9

.Lj_loop:
    cmp     %r13, %r9
    jge     .Lnext_i

    # Compute full byte offset for (i, j, 0)
    # offset = 8*n*n*i + 8*n*j
    mov     %r10, %rax
    mov     %r9, %r11
    imul    %rbx, %r11           # r11 = 8*n*j
    add     %rax, %r11           # r11 = total offset = 8*n*n*i + 8*n*j

    # Set up line pointers
    # src (i,j,0)   = rdx + r11
    # dst (i,j,0)   = rcx + r11
    mov     %rdx, %rax
    add     %r11, %rax
    mov     %rax, %r12           # r12 = src (i,j,0)
    mov     %rcx, %rax
    add     %r11, %rax
    mov     %rax, %rbp           # rbp = dst (i,j,0)

    # k loop: k = 1 to n-2
    mov     $1, %r11             # k = 1

    # Compute vector part limit: process 4 doubles at a time
    # Vector part is valid while k <= n - 5 (so k+3 <= n-2)
    # i.e., 8*k <= 8*(n-5), so we use r13_vec_end = 8*(n-5) for the k*8 value
    # Let's compute n-5
    mov     %rsi, %rax
    cmp     $5, %rax
    jl      .Lk_scalar_start     # n < 5: no vector part at all
    sub     $5, %rax
    shl     $3, %rax             # rax = 8*(n-5)
    mov     %rax, %r11           # Wait, r11 is k. Let me use a different approach.
    # Actually, let's just check if we can do vector: k starts at 1, vector works if 1 <= n-5 i.e. n >= 6
    # Let's restructure:
    # Vector part: while k <= n-5, process 4
    # Scalar part: while k < n-1, process 1

    # Let me redo this more carefully
    # r11 = k (current k value)
    # Vector: process while k + 3 <= n - 2, i.e., k <= n - 5
    # So compute n_minus_5 = n - 5
    mov     %rsi, %rax
    sub     $5, %rax
    # rax = n - 5. If n < 5, rax is negative (but n >= 3, so n-5 could be -2 or -1)
    # We only do vector if rax >= 1 (i.e., n >= 6)
    cmp     $1, %rax
    jl      .Lk_scalar_start

.Lk_vector:
    # Check if k <= n-5
    cmp     %rax, %r11
    jg      .Lk_scalar_start

    # Vector part: process 4 doubles at position k, k+1, k+2, k+3
    # 8*k
    mov     %r11, %r10
    shl     $3, %r10             # r10 = 8*k

    # Load centre values
    vmovupd (%r12, %r10, 1), %ymm0

    # Load i-1 and i+1
    mov     %r12, %r9
    sub     %r14, %r9
    vmovupd (%r9, %r10, 1), %ymm1
    mov     %r12, %r9
    add     %r14, %r9
    vmovupd (%r9, %r10, 1), %ymm2

    # Load j-1 and j+1
    mov     %r12, %r9
    sub     %rbx, %r9
    vmovupd (%r9, %r10, 1), %ymm3
    mov     %r12, %r9
    add     %rbx, %r9
    vmovupd (%r9, %r10, 1), %ymm4

    # Load k-1 and k+1
    # k-1: offset = 8*k - 8
    # k+1: offset = 8*k + 8
    vmovupd -8(%r12, %r10, 1), %ymm5
    vmovupd 8(%r12, %r10, 1), %ymm6

    # Compute 2*c
    vaddpd  %ymm0, %ymm0, %ymm7

    # d_i = (i+1) - 2*c + (i-1)
    vsubpd  %ymm7, %ymm2, %ymm7
    vaddpd  %ymm1, %ymm7, %ymm7

    # d_j = (j+1) - 2*c + (j-1)
    vsubpd  %ymm7, %ymm4, %ymm8
    vaddpd  %ymm3, %ymm8, %ymm8

    # d_k = (k+1) - 2*c + (k-1)
    vsubpd  %ymm7, %ymm6, %ymm9
    vaddpd  %ymm5, %ymm9, %ymm9

    # Sum the three differences
    vaddpd  %ymm7, %ymm8, %ymm10
    vaddpd  %ymm9, %ymm10, %ymm10

    # Multiply by 0.125
    vmulpd  %ymm15, %ymm10, %ymm10

    # Add original centre value
    vaddpd  %ymm0, %ymm10, %ymm10

    # Store result
    vmovupd %ymm10, (%rbp, %r10, 1)

    # Advance k by 4
    add     $4, %r11
    cmp     %rax, %r11           # rax = n-5
    jle     .Lk_vector

.Lk_scalar_start:
    # Scalar part: while k < n-1 (i.e., k <= n-2)
    cmp     %r13, %r11
    jge     .Lk_done

.Lk_scalar:
    # r11 = k
    # Compute 8*k
    mov     %r11, %rax
    shl     $3, %rax             # rax = 8*k

    # c = A[i][j][k] at r12 + rax
    movsd   (%r12, %rax, 1), %xmm0

    # c_im = A[i-1][j][k] = (r12 - r14) + rax
    mov     %r12, %r9
    sub     %r14, %r9
    movsd   (%r9, %rax, 1), %xmm1

    # c_ip = A[i+1][j][k] = (r12 + r14) + rax
    mov     %r12, %r9
    add     %r14, %r9
    movsd   (%r9, %rax, 1), %xmm2

    # c_jm = A[i][j-1][k] = (r12 - rbx) + rax
    mov     %r12, %r9
    sub     %rbx, %r9
    movsd   (%r9, %rax, 1), %xmm3

    # c_jp = A[i][j+1][k] = (r12 + rbx) + rax
    mov     %r12, %r9
    add     %rbx, %r9
    movsd   (%r9, %rax, 1), %xmm4

    # c_km = A[i][j][k-1] = r12 + 8*(k-1) = r12 + rax - 8
    mov     %r12, %r9
    add     %rax, %r9
    sub     $8, %r9
    movsd   (%r9), %xmm5

    # c_kp = A[i][j][k+1] = r12 + 8*(k+1) = r12 + rax + 8
    mov     %r12, %r9
    add     %rax, %r9
    add     $8, %r9
    movsd   (%r9), %xmm6

    # d_i = c_ip - 2*c + c_im
    vsubpd  %xmm0, %xmm0, %xmm7
    vsubpd  %xmm7, %xmm2, %xmm7
    vaddpd  %xmm1, %xmm7, %xmm7

    # d_j = c_jp - 2*c + c_jm
    vsubpd  %xmm7, %xmm4, %xmm8
    vaddpd  %xmm3, %xmm8, %xmm8

    # d_k = c_kp - 2*c + c_km
    vsubpd  %xmm7, %xmm6, %xmm9
    vaddpd  %xmm5, %xmm9, %xmm9

    # result = c + 0.125 * (d_i + d_j + d_k)
    vaddpd  %xmm7, %xmm8, %xmm10
    vaddpd  %xmm9, %xmm10, %xmm10
    vmulpd  %ymm15, %xmm10, %xmm10
    vaddpd  %xmm0, %xmm10, %xmm10

    # Store to dst (i,j,k) = rbp + rax
    movsd   %xmm10, (%rbp, %rax, 1)

    # Next k
    inc     %r11
    cmp     %r13, %r11
    jle     .Lk_scalar

.Lk_done:
    # Next j
    inc     %r9
    jmp     .Lj_loop

.Lnext_i:
    inc     %r8
    jmp     .Li_loop

.Lnext_half:
    xchg    %rdx, %rcx
    dec     %r15
    jmp     .Lhalf_step

.Ldone:
    vzeroupper
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbp
    pop     %rbx
    ret

    .section .rodata
    .align 8
.Lconst_0125:
    .double 0.125
    .size .Lconst_0125, 8
