# void trmm(long m, long n, double alpha, const double *A, double *B)
#
# Computes, for each row i of B in increasing order:
#   B[i][j] <- alpha * (B[i][j] + sum_{k=i+1..m-1} A[k][i] * B[k][j])
#
# A (m x m, unit lower triangular) and B (m x n) are row-major.
# Rows are processed in increasing i; row i only reads rows k > i,
# which have not been overwritten yet, so the update is done in place.
#
# GNU assembler, AT&T syntax, x86-64 System V.

    .text
    .globl  trmm
    .type   trmm, @function
trmm:
    # rdi = m, rsi = n, xmm0 = alpha, rdx = A, rcx = B
    push    %rbx
    push    %rbp
    push    %r12
    vbroadcastsd %xmm0, %ymm0        # ymm0 = alpha in all lanes (low lane = alpha)

    mov     %rsi, %r12
    and     $-4, %r12                # r12 = n & -4 (vector column bound)
    mov     %rcx, %r8                # r8 = B row i pointer
    xor     %r9d, %r9d               # r9 = i

.Louter:
    # --- accumulation: for k = i+1 .. m-1 add A[k][i] * row k into row i ---
    lea     1(%r9), %r11             # r11 = k = i + 1
    lea     (%r8,%rsi,8), %r10       # r10 = B row i+1 pointer
    cmp     %rdi, %r11
    jae     .Lscale                  # no k iterations (i == m-1 or m == 1)

    # rax = &A[i+1][i] = A + 8*((i+1)*m + i)
    mov     %r9, %rax
    imul    %rdi, %rax               # i * m
    add     %r9, %rax                # i*m + i
    shl     $3, %rax
    add     %rdx, %rax               # &A[i][i]
    lea     (%rax,%rdi,8), %rax      # + 8*m -> &A[i+1][i]

.Lkloop:
    vbroadcastsd (%rax), %ymm2       # ymm2 = A[k][i]

    # vector part: j = 0 .. n4-1, 4 doubles at a time
    xor     %ebx, %ebx               # rbx = j
    cmp     %r12, %rbx
    jae     .Lvec_done
.Lvec:
    vmovupd (%r10,%rbx,8), %ymm3
    vmulpd  %ymm2, %ymm3, %ymm3      # A[k][i] * B[k][j..j+3]
    vaddpd  (%r8,%rbx,8), %ymm3, %ymm3
    vmovupd %ymm3, (%r8,%rbx,8)
    add     $4, %rbx
    cmp     %r12, %rbx
    jb      .Lvec
.Lvec_done:

    # scalar part: j = n4 .. n-1
    mov     %r12, %rbp               # rbp = j
    cmp     %rsi, %rbp
    jae     .Lscal_done
.Lscal:
    vmovsd  (%r10,%rbp,8), %xmm3
    vmulsd  %xmm2, %xmm3, %xmm3
    vaddsd  (%r8,%rbp,8), %xmm3, %xmm3
    vmovsd  %xmm3, (%r8,%rbp,8)
    inc     %rbp
    cmp     %rsi, %rbp
    jb      .Lscal
.Lscal_done:

    lea     (%r10,%rsi,8), %r10      # next B row k
    lea     (%rax,%rdi,8), %rax      # &A[k][i] -> &A[k+1][i]  (stride 8*m)
    inc     %r11
    cmp     %rdi, %r11
    jb      .Lkloop

.Lscale:
    # --- scale row i by alpha ---
    # vector part
    xor     %ebx, %ebx
    cmp     %r12, %rbx
    jae     .Lcvec_done
.Lcvec:
    vmovupd (%r8,%rbx,8), %ymm3
    vmulpd  %ymm0, %ymm3, %ymm3
    vmovupd %ymm3, (%r8,%rbx,8)
    add     $4, %rbx
    cmp     %r12, %rbx
    jb      .Lcvec
.Lcvec_done:

    # scalar part
    mov     %r12, %rbp
    cmp     %rsi, %rbp
    jae     .Lcscal_done
.Lcscal:
    vmovsd  (%r8,%rbp,8), %xmm3
    vmulsd  %xmm0, %xmm3, %xmm3
    vmovsd  %xmm3, (%r8,%rbp,8)
    inc     %rbp
    cmp     %rsi, %rbp
    jb      .Lcscal
.Lcscal_done:

    lea     (%r8,%rsi,8), %r8        # next B row i
    inc     %r9
    cmp     %rdi, %r9
    jb      .Louter

    pop     %r12
    pop     %rbp
    pop     %rbx
    vzeroupper
    ret
    .size   trmm, .-trmm
