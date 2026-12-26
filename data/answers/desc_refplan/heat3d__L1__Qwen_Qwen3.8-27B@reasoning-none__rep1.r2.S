.text
.globl heat3d
.type  heat3d, @function

heat3d:
    push   %rbx
    push   %rbp
    push   %r12
    push   %r13
    push   %r14
    push   %r15

    # tsteps in %rdi, n in %rsi, A in %rdx, B in %rcx
    # r15 = 8 * n * n (bytes per i-plane)
    mov    %rsi, %r15
    shl    $3, %r15

    # rdi = 2 * tsteps (half-steps)
    lea    (%rdi, %rdi), %rdi

    # r14 = current source pointer (A initially)
    # rbp = current destination pointer (B initially)
    mov    %rdx, %r14
    mov    %rcx, %rbp

    # r12 = 8 * n (bytes per j-line)
    mov    %rsi, %r12
    shl    $3, %r12

    # r13 = n - 2 (last interior index)
    lea    (%rsi, $-2), %r13

    # r11 = max k for vector part: 1 + ((n - 2) & -4)
    # We'll compute: inner_k_max = ((n-2) & ~3) + 1
    # Actually, vector part goes from k=1 while k < 1 + ((n-2) & -4)
    # Let's compute n_minus_2 = n - 2
    # inner_vec_end = 1 + ((n-2) & -4)
    # But wait, the plan says: r11 = 1 + ((n - 2) & -4)
    # Let's re-read: "r11 the end of the vector part over k, 1 + ((n - 2) & -4)"
    # So vector k goes from 1 to r11-1 inclusive? Or k < r11?
    # The plan says: "k from 1 while k < r11, step 4"
    # So r11 should be the exclusive upper bound.
    # For n=3: n-2=1, (1 & -4) = 0, r11 = 1. k starts at 1, 1 < 1 is false, so no vector.
    # For n=4: n-2=2, (2 & -4) = 0, r11 = 1. k=1, 1<1 false. No vector.
    # For n=5: n-2=3, (3 & -4) = 0, r11 = 1. k=1, 1<1 false. No vector.
    # For n=6: n-2=4, (4 & -4) = 4, r11 = 5. k=1, 1<5 true. Then k=5, 5<5 false.
    #   So k=1 only. That's one ymm load of 4 doubles at k=1,2,3,4.
    #   But interior k range is 1 to n-2=4. So k=1,2,3,4 are all interior.
    #   The vector load at k=1 reads k=1,2,3,4. That's correct.
    # For n=7: n-2=5, (5 & -4) = 4, r11 = 5. k=1, 1<5 true. k=5, 5<5 false.
    #   Vector: k=1, reads 1,2,3,4. Scalar: k=5.
    # This looks correct.

    # Compute r11 = 1 + ((n-2) & -4)
    mov    %rsi, %r11
    lea    (%r11, $-2), %r11
    and    $~3, %r11
    inc    %r11

    # ymm15 = 0.125
    vmovd  $0x3FB00000, %xmm15
    vshufpd $0, %xmm15, %xmm15, %ymm15

.Lhalf:
    test   %rdi, %rdi
    jz     .Ldone

    # i from 1 to n-2
    mov    $1, %r8
.Li:
    cmp    %r13, %r8
    jg     .Lnext_i_done

    # j from 1 to n-2
    mov    $1, %r9
.Lj:
    cmp    %r13, %r9
    jg     .Lnext_j_done

    # Compute byte offset for (i, j, 0)
    # offset = (i * n + j) * 8 * n = i * (8 * n * n) + j * (8 * n)
    # offset = i * r15 + j * r12
    mov    %r8, %rax
    imul   %r15, %rax
    mov    %r9, %rbx
    imul   %r12, %rbx
    add    %rbx, %rax

    # Source line pointer (i, j, 0)
    lea    (%r14, %rax), %r8_src
    # Destination line pointer (i, j, 0)
    lea    (%rbp, %rax), %rbx_dst

    # Pointer to line i-1: subtract r15
    # Pointer to line i+1: add r15
    # Pointer to line j-1: subtract r12
    # Pointer to line j+1: add r12
    lea    (%r8_src, %r15), %r14_ip1
    lea    (%r8_src, -%r15), %r14_im1
    lea    (%r8_src, %r12), %r14_jp1
    lea    (%r8_src, -%r12), %r14_jm1

    # Vector part: k from 1 while k < r11, step 4
    mov    $1, %r10
.Lkvec:
    cmp    %r11, %r10
    jge    .Lkscalar

    shl    $3, %r10
    mov    %r10, %rdi
    shl    $3, %rdi
    lea    (%rdi, $8), %rdi
    lea    (%rdi, -8), %rdi

    # c = centre at r8_src + r10
    vmovupd (%r8_src, %r10), %ymm0
    # c + c
    vaddpd %ymm0, %ymm0, %ymm1
    # d_k = (r8_src + r10 + 8) - (c+c) + (r8_src + r10 - 8)
    vmovupd (%r8_src, %r10, 1, 8), %ymm2  # k+1
    vmovupd (%r8_src, %r10, 1, -8), %ymm3 # k-1
    vaddpd %ymm2, %ymm3, %ymm2
    vsubpd %ymm1, %ymm2, %ymm2
    # d_j = (line j+1 at k) - (c+c) + (line j-1 at k)
    vmovupd (%r14_jp1, %r10), %ymm3
    vmovupd (%r14_jm1, %r10), %ymm4
    vaddpd %ymm3, %ymm4, %ymm3
    vsubpd %ymm1, %ymm3, %ymm3
    # d_i = (line i+1 at k) - (c+c) + (line i-1 at k)
    vmovupd (%r14_ip1, %r10), %ymm4
    vmovupd (%r14_im1, %r10), %ymm5
    vaddpd %ymm4, %ymm5, %ymm4
    vsubpd %ymm1, %ymm4, %ymm4

    # result = c + 0.125 * (d_i + d_j + d_k)
    vaddpd %ymm2, %ymm3, %ymm2
    vaddpd %ymm4, %ymm2, %ymm2
    vmulpd %ymm15, %ymm2, %ymm2
    vaddpd %ymm0, %ymm2, %ymm0

    vmovupd %ymm0, (%rbx_dst, %r10)

    add    $4, %r10
    cmp    %r11, %r10
    jl     .Lkvec

.Lkscalar:
    # Scalar part: k from 1 to n-2 (inclusive), but skip if already done by vector
    # If vector ran, r10 >= r11. If not, r10 == 1.
    # We need to handle k from max(1, r11) to n-2.
    # Actually, if vector part ran, it covered k=1 to r11-1.
    # So scalar should start at r11 if r11 > 1, else at 1.
    # But r11 is the exclusive upper bound for vector, so vector covered up to r11-1.
    # Scalar should cover k from r11 to n-2, if r11 <= n-2.

    mov    %r11, %r10
    cmp    %r13, %r10
    jg     .Lnext_j

.Lks:
    cmp    %r13, %r10
    jg     .Lnext_j

    mov    %r10, %rax
    imul   $8, %rax

    # c = A[i][j][k]
    movsd  (%r8_src, %rax), %xmm0
    # c2 = 2*c
    addsd  %xmm0, %xmm0, %xmm1

    # d_k
    movsd  8(%r8_src, %rax), %xmm2
    movsd  -8(%r8_src, %rax), %xmm3
    addsd  %xmm2, %xmm3, %xmm2
    subsd  %xmm1, %xmm2, %xmm2

    # d_j
    movsd  (%r14_jp1, %rax), %xmm3
    movsd  (%r14_jm1, %rax), %xmm4
    addsd  %xmm3, %xmm4, %xmm3
    subsd  %xmm1, %xmm3, %xmm3

    # d_i
    movsd  (%r14_ip1, %rax), %xmm4
    movsd  (%r14_im1, %rax), %xmm5
    addsd  %xmm4, %xmm5, %xmm4
    subsd  %xmm1, %xmm4, %xmm4

    # sum = d_k + d_j + d_i
    addsd  %xmm2, %xmm3, %xmm2
    addsd  %xmm4, %xmm2, %xmm2
    # result = c + 0.125 * sum
    mulsd  %xmm15, %xmm2, %xmm2
    addsd  %xmm0, %xmm2, %xmm2

    movsd  %xmm2, (%rbx_dst, %rax)

    add    $1, %r10
    cmp    %r13, %r10
    jle    .Lks

.Lnext_j:
    add    $1, %r9
    cmp    %r13, %r9
    jle    .Lj
    jmp    .Lnext_i_done

.Lnext_i_done:
    add    $1, %r8
    cmp    %r13, %r8
    jle    .Li

.Lnext_j_done:
    # No-op, just for structure
.Ldone_i:
    dec    %rdi
    # Swap source and destination
    xchg   %r14, %rbp
    jnz    .Lhalf

    vzeroupper
    pop    %r15
    pop    %r14
    pop    %r13
    pop    %r12
    pop    %rbp
    pop    %rbx
    ret

.size heat3d, .-heat3d
