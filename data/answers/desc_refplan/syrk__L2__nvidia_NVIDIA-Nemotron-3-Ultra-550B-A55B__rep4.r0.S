.globl syrk
.type syrk,@function
syrk:
    push    %rbx                    # save callee-saved rbx

    # Arguments:
    # rdi = n, rsi = m, xmm0 = alpha, xmm1 = beta, rdx = C, rcx = A
    mov     %rdx, %r9               # r9 = current row of C (starts at C)
    mov     %rcx, %r8               # r8 = row i of A (starts at A)
    mov     %rsi, %rbx              # rbx = m
    and     $-4, %rbx               # rbx = m & -4 (vector loop bound)
    xor     %rdx, %rdx              # rdx = i = 0

.Louter:
    cmp     %rdi, %rdx              # compare i with n
    jge     .Lend_outer

    mov     %rcx, %r10              # r10 = row j of A (reset to A base)
    xor     %r11, %r11              # r11 = j = 0

.Linner:
    # Dot product of row i (r8) and row j (r10)
    vxorpd  %ymm2, %ymm2, %ymm2     # ymm2 = 0 (vector accumulator)
    xor     %rax, %rax              # rax = k = 0

.Lvec_loop:
    cmp     %rbx, %rax              # k < m_vec?
    jge     .Lvec_done
    vmovupd (%r8,%rax,8), %ymm3     # load A[i][k..k+3]
    vmulpd  (%r10,%rax,8), %ymm3, %ymm3  # multiply by A[j][k..k+3]
    vaddpd  %ymm3, %ymm2, %ymm2     # accumulate
    add     $4, %rax                # k += 4
    jmp     .Lvec_loop
.Lvec_done:

    # Reduce ymm2 (4 doubles) to scalar in xmm2
    vextractf128 $1, %ymm2, %xmm3   # high 128 bits
    vaddpd  %xmm3, %xmm2, %xmm2     # add high to low
    vhaddpd %xmm2, %xmm2, %xmm2     # horizontal add pairs
    vmovhlps %xmm2, %xmm3           # move high 64 to low of xmm3
    vaddsd  %xmm3, %xmm2, %xmm2     # xmm2 = total vector sum

    # Scalar tail: k from rax (m_vec) to m-1
.Lscalar_loop:
    cmp     %rsi, %rax              # k < m?
    jge     .Lscalar_done
    vmovsd  (%r8,%rax,8), %xmm3     # load A[i][k]
    vmulsd  (%r10,%rax,8), %xmm3, %xmm3  # multiply by A[j][k]
    vaddsd  %xmm3, %xmm2, %xmm2     # accumulate
    inc     %rax
    jmp     .Lscalar_loop
.Lscalar_done:

    # Update C[i][j] = beta * C[i][j] + alpha * dot
    vmovsd  (%r9,%r11,8), %xmm3     # load C[i][j]
    vmulsd  %xmm1, %xmm3, %xmm3     # beta * C[i][j]
    vmulsd  %xmm0, %xmm2, %xmm2     # alpha * dot
    vaddsd  %xmm2, %xmm3, %xmm3     # sum
    vmovsd  %xmm3, (%r9,%r11,8)     # store back

    inc     %r11                    # j++
    cmp     %rdx, %r11              # j <= i?
    jle     .Linner

    # Advance to next row of C and A
    lea     (%r9,%rdi,8), %r9       # r9 += 8 * n (next row of C)
    lea     (%r8,%rsi,8), %r8       # r8 += 8 * m (next row of A)
    inc     %rdx                    # i++
    jmp     .Louter

.Lend_outer:
    pop     %rbx
    vzeroupper
    ret
.size syrk, .-syrk
