/* call-id: 909363 */

    .text
    .globl syrk
    .type  syrk, @function
    .p2align 4

# void syrk(long n, long m, double alpha, double beta, double *C, const double *A)
#
#   for i = 0 .. n-1:
#     for j = 0 .. i:
#       C[i*n + j] = beta*C[i*n + j] + alpha * sum_k A[i*m + k] * A[j*m + k]
#
# Row i of C is processed in groups of 4 columns: for a block j..j+3 the kernel
# computes the four dot products A_i . A_{j+t} simultaneously, reusing the load
# of A_i[k..k+3] (4-wide AVX, no FMA assumed).  Leftover columns of a row
# ((i+1) % 4) and leftover k values (m % 4) are handled by scalar loops.
#
# Registers:
#   r15 = n            r14 = m            r13 = A base
#   r12 = i            rbp = &A[i][0]     rbx = &C[i][0]
#   rax = &C[i][j]     rdx = &A[j][0]     stack slot [rsp] = blocks left
#   kernel: rsi = k*8, r8..r11 = &A[j..j+3][0], rcx = counts, rdx block base
#   xmm8 = alpha, xmm9 = beta, ymm1..4 dot accumulators, xmm10..13 remainders
#   ymm5 = A_i vector, ymm6 = row vector / product, xmm5..7 = temps

syrk:
    push   %rbx
    push   %rbp
    push   %r12
    push   %r13
    push   %r14
    push   %r15
    sub    $16, %rsp                 # scratch slot for the per-row block count

    mov    %rdi, %r15                # n
    mov    %rsi, %r14                # m
    vmovapd %xmm0, %xmm8             # alpha
    vmovapd %xmm1, %xmm9             # beta
    mov    %rdx, %rbx                # current C row base
    mov    %rcx, %r13                # A base
    mov    %rcx, %rbp                # current A row base (row i)
    xor    %r12, %r12                # i = 0

.Lrow:
    lea    1(%r12), %rcx             # i + 1 columns to update in this row
    shr    $2, %rcx                  # number of full 4-column blocks
    mov    %rcx, (%rsp)
    mov    %rbx, %rax                # rax = &C[i][j], starting at j = 0
    mov    %r13, %rdx                # rdx = &A[j][0], starting at j = 0
    test   %rcx, %rcx
    jz     .Ltail_pre

.Lblk:
    mov    %rdx, %r8                 # r8  = &A[j+0][0]
    lea    (%r8,%r14,8), %r9         # r9  = &A[j+1][0]
    lea    (%r9,%r14,8), %r10        # r10 = &A[j+2][0]
    lea    (%r10,%r14,8), %r11       # r11 = &A[j+3][0]
    vpxor  %xmm1, %xmm1, %xmm1       # acc[0] = 0
    vpxor  %xmm2, %xmm2, %xmm2       # acc[1] = 0
    vpxor  %xmm3, %xmm3, %xmm3       # acc[2] = 0
    vpxor  %xmm4, %xmm4, %xmm4       # acc[3] = 0
    vpxor  %xmm10, %xmm10, %xmm10    # remdot[0] = 0
    vpxor  %xmm11, %xmm11, %xmm11    # remdot[1] = 0
    vpxor  %xmm12, %xmm12, %xmm12    # remdot[2] = 0
    vpxor  %xmm13, %xmm13, %xmm13    # remdot[3] = 0
    xor    %rsi, %rsi                # rsi = byte offset k*8
    mov    %r14, %rcx
    shr    $2, %rcx                  # number of 4-wide k chunks
    jz     .Lrem_setup

.Lkvec:
    vmovupd (%rbp,%rsi,1), %ymm5     # A[i][k .. k+3]
    vmovupd (%r8,%rsi,1), %ymm6
    vmulpd  %ymm6, %ymm5, %ymm6
    vaddpd  %ymm6, %ymm1, %ymm1      # acc[0] += A_i * A_{j+0}
    vmovupd (%r9,%rsi,1), %ymm6
    vmulpd  %ymm6, %ymm5, %ymm6
    vaddpd  %ymm6, %ymm2, %ymm2      # acc[1] += A_i * A_{j+1}
    vmovupd (%r10,%rsi,1), %ymm6
    vmulpd  %ymm6, %ymm5, %ymm6
    vaddpd  %ymm6, %ymm3, %ymm3      # acc[2] += A_i * A_{j+2}
    vmovupd (%r11,%rsi,1), %ymm6
    vmulpd  %ymm6, %ymm5, %ymm6
    vaddpd  %ymm6, %ymm4, %ymm4      # acc[3] += A_i * A_{j+3}
    add    $32, %rsi
    dec    %rcx
    jnz    .Lkvec

.Lrem_setup:
    mov    %r14, %rcx
    and    $3, %rcx                  # leftover k values (m % 4)
    jz     .Lepi

.Lrem:
    vmovsd  (%rbp,%rsi,1), %xmm5     # A[i][k]
    vmulsd  (%r8,%rsi,1), %xmm5, %xmm6
    vaddsd  %xmm6, %xmm10, %xmm10
    vmulsd  (%r9,%rsi,1), %xmm5, %xmm6
    vaddsd  %xmm6, %xmm11, %xmm11
    vmulsd  (%r10,%rsi,1), %xmm5, %xmm6
    vaddsd  %xmm6, %xmm12, %xmm12
    vmulsd  (%r11,%rsi,1), %xmm5, %xmm6
    vaddsd  %xmm6, %xmm13, %xmm13
    add    $8, %rsi
    dec    %rcx
    jnz    .Lrem

.Lepi:
    # dot = hsum(acc) + remdot ; C[i][j+t] = beta*C[i][j+t] + alpha*dot
    vextractf128 $1, %ymm1, %xmm5
    vaddpd  %xmm5, %xmm1, %xmm5
    vhaddpd %xmm5, %xmm5, %xmm5
    vaddsd  %xmm10, %xmm5, %xmm5
    vmulsd  %xmm8, %xmm5, %xmm5      # alpha * dot
    vmovsd  (%rax), %xmm6
    vmulsd  %xmm9, %xmm6, %xmm6      # beta * C[i][j]
    vaddsd  %xmm5, %xmm6, %xmm6
    vmovsd  %xmm6, (%rax)
    add    $8, %rax

    vextractf128 $1, %ymm2, %xmm5
    vaddpd  %xmm5, %xmm2, %xmm5
    vhaddpd %xmm5, %xmm5, %xmm5
    vaddsd  %xmm11, %xmm5, %xmm5
    vmulsd  %xmm8, %xmm5, %xmm5
    vmovsd  (%rax), %xmm6
    vmulsd  %xmm9, %xmm6, %xmm6
    vaddsd  %xmm5, %xmm6, %xmm6
    vmovsd  %xmm6, (%rax)
    add    $8, %rax

    vextractf128 $1, %ymm3, %xmm5
    vaddpd  %xmm5, %xmm3, %xmm5
    vhaddpd %xmm5, %xmm5, %xmm5
    vaddsd  %xmm12, %xmm5, %xmm5
    vmulsd  %xmm8, %xmm5, %xmm5
    vmovsd  (%rax), %xmm6
    vmulsd  %xmm9, %xmm6, %xmm6
    vaddsd  %xmm5, %xmm6, %xmm6
    vmovsd  %xmm6, (%rax)
    add    $8, %rax

    vextractf128 $1, %ymm4, %xmm5
    vaddpd  %xmm5, %xmm4, %xmm5
    vhaddpd %xmm5, %xmm5, %xmm5
    vaddsd  %xmm13, %xmm5, %xmm5
    vmulsd  %xmm8, %xmm5, %xmm5
    vmovsd  (%rax), %xmm6
    vmulsd  %xmm9, %xmm6, %xmm6
    vaddsd  %xmm5, %xmm6, %xmm6
    vmovsd  %xmm6, (%rax)
    add    $8, %rax

    lea    (%r11,%r14,8), %rdx       # advance block base by 4 rows
    decq   (%rsp)
    jnz    .Lblk

.Ltail_pre:
    mov    %r14, %rdi
    shl    $3, %rdi                  # rdi = 8*m (byte length of an A row)
    lea    1(%r12), %rcx
    and    $3, %rcx                  # leftover columns = (i+1) % 4
    jz     .Lrow_done

.Ltail:
    vpxor  %xmm7, %xmm7, %xmm7       # dot = 0
    xor    %rsi, %rsi
    cmp    %rdi, %rsi
    jae    .Ltk_done
.Ltk:
    vmovsd  (%rbp,%rsi,1), %xmm5     # A[i][k]
    vmulsd  (%rdx,%rsi,1), %xmm5, %xmm5   # * A[j][k]
    vaddsd  %xmm5, %xmm7, %xmm7
    add    $8, %rsi
    cmp    %rdi, %rsi
    jb     .Ltk
.Ltk_done:
    vmulsd  %xmm8, %xmm7, %xmm7      # alpha * dot
    vmovsd  (%rax), %xmm6
    vmulsd  %xmm9, %xmm6, %xmm6      # beta * C[i][j]
    vaddsd  %xmm7, %xmm6, %xmm6
    vmovsd  %xmm6, (%rax)
    add    $8, %rax
    lea    (%rdx,%r14,8), %rdx       # -> next A row
    dec    %rcx
    jnz    .Ltail

.Lrow_done:
    lea    (%rbx,%r15,8), %rbx       # next C row
    lea    (%rbp,%r14,8), %rbp       # next A row
    inc    %r12
    cmp    %r15, %r12
    jb     .Lrow

    vzeroupper
    add    $16, %rsp
    pop    %r15
    pop    %r14
    pop    %r13
    pop    %r12
    pop    %rbp
    pop    %rbx
    ret

    .size  syrk, .-syrk
    .section .note.GNU-stack,"",@progbits
