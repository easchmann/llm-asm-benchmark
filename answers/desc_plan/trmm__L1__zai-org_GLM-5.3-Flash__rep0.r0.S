# void trmm(long m, long n, double alpha, const double *A, double *B)
#
# B[i][j] <- alpha * (B[i][j] + sum_{k=i+1..m-1} A[k][i] * B[k][j])
#
# A: m x m unit lower triangular (only subdiagonal entries read, column i:
#    elements A[k][i] for k > i), B: m x n. Both row-major. No aliasing.
#
# GNU as, AT&T syntax, System V x86-64 Linux. Uses AVX/AVX2 (no AVX-512, no FMA).

    .text
    .globl trmm
    .type  trmm, @function
trmm:
    push  %rbx
    push  %r12
    push  %r13
    push  %r15

    # --- set up persistent state ---
    sub   $16, %rsp
    vmovsd %xmm0, (%rsp)            # stash alpha for broadcasting
    vbroadcastsd (%rsp), %ymm0      # ymm0 = alpha in all four lanes
                                    # xmm0 keeps alpha in its low lane

    mov   %rdi, %r10                # r10 = m
    mov   %rdi, %r9
    shl   $3, %r9                   # r9  = 8*m  (row stride of A in bytes)
    mov   %rsi, %r11                # r11 = n
    mov   %rsi, %r15
    shl   $3, %r15                  # r15 = 8*n  (row stride of B in bytes)
    mov   %rdx, %r13                # r13 = A base
    mov   %rcx, %rbx                # rbx = &B[i][0] for the current row i
    xor   %r12, %r12                # r12 = i

.Lrow_loop:
    # ---- 4-wide (AVX) column blocks: j = 0 .. 4*(n>>2)-1 ----
    mov   %rbx, %rsi                # rsi = column pointer p in row i
    mov   %r11, %rax
    shr   $2, %rax                  # rax = number of 4-wide blocks
    test  %rax, %rax
    jz    .Lvec_done

.Lvec_block:
    lea   (%r13,%r12,8), %rcx       # rcx = &A[i][i], walks down by 8*m per k
    lea   (%rsi,%r15), %rdx         # rdx = &B[i+1][j], walks down by 8*n per k
    vxorpd %ymm1, %ymm1, %ymm1      # accumulator for sum over k

    mov   %r10, %r8
    sub   %r12, %r8                 # r8 = m - i  (always >= 1)
    dec   %r8                        # r8 = m - 1 - i  (iteration count; may be 0)
    jz    .Lkdone

.Lkloop:
    vbroadcastsd (%rcx), %ymm2      # ymm2 = A[k][i]
    vmovupd (%rdx), %ymm3           # ymm3 = B[k][j..j+3]
    vmulpd %ymm2, %ymm3, %ymm3      # A[k][i] * B[k][j..j+3]
    vaddpd %ymm3, %ymm1, %ymm1      # acc += ...
    add   %r9, %rcx                 # aptr += 8*m
    add   %r15, %rdx                # bptr += 8*n
    dec   %r8
    jnz   .Lkloop

.Lkdone:
    vmovupd (%rsi), %ymm3           # ymm3 = B[i][j..j+3] (original values)
    vaddpd %ymm3, %ymm1, %ymm1      # acc = sum + B[i][j..j+3]
    vmulpd %ymm0, %ymm1, %ymm1      # acc *= alpha
    vmovupd %ymm1, (%rsi)           # store back
    add   $32, %rsi
    dec   %rax
    jnz   .Lvec_block

.Lvec_done:
    # ---- scalar tail: j = 4*(n>>2) .. n-1 ----
    # rsi already points at rbx + 32*(n>>2) (or rbx if no blocks were done)
    mov   %r11, %rax
    and   $3, %rax                  # rax = n & 3
    test  %rax, %rax
    jz    .Ltail_done

.Ltail_loop:
    lea   (%r13,%r12,8), %rcx       # rcx = &A[i][i]
    lea   (%rsi,%r15), %rdx         # rdx = &B[i+1][j]
    vxorpd %xmm1, %xmm1, %xmm1

    mov   %r10, %r8
    sub   %r12, %r8
    dec   %r8                       # r8 = m - 1 - i
    jz    .Ltailk_done

.Ltailk_loop:
    vmovsd (%rcx), %xmm2            # A[k][i]
    vmovsd (%rdx), %xmm3            # B[k][j]
    vmulsd %xmm2, %xmm3, %xmm3
    vaddsd %xmm3, %xmm1, %xmm1
    add   %r9, %rcx
    add   %r15, %rdx
    dec   %r8
    jnz   .Ltailk_loop

.Ltailk_done:
    vmovsd (%rsi), %xmm3            # B[i][j] (original)
    vaddsd %xmm3, %xmm1, %xmm1
    vmulsd %xmm0, %xmm1, %xmm1      # * alpha (low lane of ymm0)
    vmovsd %xmm1, (%rsi)            # store exactly 8 bytes
    add   $8, %rsi
    dec   %rax
    jnz   .Ltail_loop

.Ltail_done:
    add   %r15, %rbx                # advance to B row i+1
    inc   %r12                      # ++i
    cmp   %r10, %r12
    jb    .Lrow_loop

    add   $16, %rsp
    vzeroupper
    pop   %r15
    pop   %r13
    pop   %r12
    pop   %rbx
    ret
    .size trmm, .-trmm
