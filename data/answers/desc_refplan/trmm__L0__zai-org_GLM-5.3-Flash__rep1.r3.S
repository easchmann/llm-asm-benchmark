# void trmm(long m, long n, double alpha, const double *A, double *B)
#
# Computes, for every i, j:
#   B[i*n+j] = alpha * (B[i*n+j] + sum_{k=i+1..m-1} A[k*m+i] * B[k*n+j])
# A is unit lower triangular (only entries with k > i are read).
#
# Strategy: process rows of B in increasing i. Row i only depends on rows
# k > i, which have not been overwritten yet, so the update can be done
# in place. For each row, a k-loop accumulates A[k][i] * row_k into row i
# (vectorized over j with an AVX 256-bit 4-double main loop and a scalar
# tail), then row i is scaled by alpha (vector + scalar tail).
#
# The k-loop is a while loop tested at the top so that for i = m-1 no
# iteration runs (previous version ran one spurious iteration reading
# A[m][i] and B row m out of bounds).
#
# GNU assembler, AT&T syntax, System V ABI. Uses AVX/AVX2 only.

    .text
    .globl  trmm
    .p2align 4
trmm:
    push    %rbx                        # callee-saved
    push    %r12                        # callee-saved

    # rdi = m, rsi = n, rdx = A, rcx = B, xmm0 = alpha
    mov     %rsi, %r12
    and     $-4, %r12                   # r12 = n & ~3  (vector length)
    vbroadcastsd %xmm0, %ymm0           # ymm0 = alpha in all lanes
                                        #   (low qword is still the scalar alpha)

    xor     %r9d, %r9d                  # r9 = i = 0
    mov     %rcx, %r8                   # r8 = B + i*n  (row i of B)

.Li_loop:                               # ---- for each row i ----
    # rax = &A[k][i], recomputed fresh from the A base pointer for each i
    mov     %r9, %r10
    imul    %rdi, %r10                  # r10 = i * m
    add     %r9, %r10                   # r10 = i * m + i
    lea     (%rdx,%r10,8), %rax         # rax = &A[i][i]
    lea     (%rax,%rdi,8), %rax         # rax = &A[i+1][i]  (first k element)
    lea     (%r8,%rsi,8), %r10          # r10 = B + (i+1)*n  (row k = i+1)

    lea     1(%r9), %r11                # r11 = k = i + 1

.Lk_loop:                               # ---- for k = i+1 .. m-1 ----
    cmp     %rdi, %r11                  # k < m ?  (test at top!)
    jge     .Lk_done

    vbroadcastsd (%rax), %ymm2          # ymm2 = A[k][i] (low qword = scalar too)

    xor     %ebx, %ebx                  # j = 0
.Lv_loop:                               # vector part: j < n & ~3, step 4
    cmp     %r12, %rbx
    jge     .Ls_loop
    vmovupd (%r8,%rbx,8), %ymm3         # B[i][j..j+3]
    vmovupd (%r10,%rbx,8), %ymm4        # B[k][j..j+3]
    vmulpd  %ymm2, %ymm4, %ymm4         # A[k][i] * B[k][j..]
    vaddpd  %ymm4, %ymm3, %ymm3         # accumulate into B[i][j..]
    vmovupd %ymm3, (%r8,%rbx,8)
    add     $4, %rbx
    jmp     .Lv_loop

.Ls_loop:                               # scalar tail: j < n
    cmp     %rsi, %rbx
    jge     .Lk_next
    vmovsd  (%r8,%rbx,8), %xmm3         # B[i][j]
    vmovsd  (%r10,%rbx,8), %xmm4        # B[k][j]
    vmulsd  %xmm2, %xmm4, %xmm4         # A[k][i] * B[k][j]
    vaddsd  %xmm4, %xmm3, %xmm3
    vmovsd  %xmm3, (%r8,%rbx,8)
    inc     %rbx
    jmp     .Ls_loop

.Lk_next:
    lea     (%rax,%rdi,8), %rax         # rax += m    (next A[k][i])
    lea     (%r10,%rsi,8), %r10         # r10 += n    (next B row k)
    inc     %r11
    jmp     .Lk_loop

.Lk_done:
                                        # ---- scale row i by alpha ----
    xor     %ebx, %ebx                  # j = 0
.Lsv_loop:                              # vector part
    cmp     %r12, %rbx
    jge     .Lss_loop
    vmovupd (%r8,%rbx,8), %ymm3
    vmulpd  %ymm0, %ymm3, %ymm3
    vmovupd %ymm3, (%r8,%rbx,8)
    add     $4, %rbx
    jmp     .Lsv_loop

.Lss_loop:                              # scalar tail
    cmp     %rsi, %rbx
    jge     .Lrow_done
    vmovsd  (%r8,%rbx,8), %xmm3
    vmulsd  %xmm0, %xmm3, %xmm3         # low qword of ymm0 is the scalar alpha
    vmovsd  %xmm3, (%r8,%rbx,8)
    inc     %rbx
    jmp     .Lss_loop

.Lrow_done:
    lea     (%r8,%rsi,8), %r8           # r8 += n    (next B row i)
    inc     %r9
    cmp     %rdi, %r9
    jl      .Li_loop

    vzeroupper
    pop     %r12
    pop     %rbx
    ret
