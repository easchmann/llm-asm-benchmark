# void trmm(long m, long n, double alpha, const double *A, double *B)
#
# Computes  B <- alpha * A^T * B,  where A is m x m unit lower triangular
# and B is m x n, both row-major. Only entries A(k,i) with k > i are read
# (the unit diagonal supplies the B(i,:) term implicitly).
#
# Algorithm (in-place, top-down over rows of B):
#   for i = 0 .. m-1:
#     for each column chunk j:
#       acc = B(i, j..)                       (unit-diagonal contribution)
#       for k = i+1 .. m-1:
#         acc += A(k,i) * B(k, j..)           (rows k > i are still original,
#                                              only rows < i were overwritten)
#       B(i, j..) = alpha * acc
#
# Rows below i are still pristine when row i is computed, and once row i is
# overwritten no later row (i' > i) ever needs it again, so no scratch
# buffer is needed.

    .text
    .globl  trmm
    .type   trmm, @function
trmm:
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    # SysV args: rdi = m, rsi = n, xmm0 = alpha, rdx = A, rcx = B
    vbroadcastsd %xmm0, %ymm15        # ymm15 = alpha broadcast to all lanes

    xor     %ebx, %ebx                # i = 0
.Li_loop:
    cmp     %rdi, %rbx                # i < m ?
    jge     .Ldone

    # r13 = B row base  = B + 8*i*n
    mov     %rbx, %rax
    imul    %rsi, %rax
    lea     (%rcx,%rax,8), %r13

    # r12 = &A(i+1, i)  = A + 8*((i+1)*m + i)   (fine: km >= 0 always,
    #                                             only used when km > 0)
    mov     %rbx, %rax
    imul    %rdi, %rax                # i*m
    add     %rdi, %rax                # i*m + m
    add     %rbx, %rax                # i*m + m + i
    lea     (%rdx,%rax,8), %r12

    # r15 = km = m - i - 1   (number of sub-diagonal entries in column i)
    mov     %rdi, %r15
    sub     %rbx, %r15
    sub     $1, %r15

    xor     %r14d, %r14d              # r14 = byte offset of column chunk in row

    # ------------------ 4-wide (AVX) vector part ------------------
    mov     %rsi, %r8
    shr     $2, %r8                   # number of full 4-double chunks
    test    %r8, %r8
    jz      .Lno_vec
.Lchunk:
    mov     %r12, %r9                 # r9 = &A(i+1, i)   (reset per chunk)
    lea     (%r13,%rsi,8), %rax       # rax = B row (i+1) base (reset per chunk)
    vmovupd (%r13,%r14,1), %ymm0      # acc = B(i, j..j+3)
    mov     %r15, %r10                # k counter
    test    %r10, %r10
    jz      .Lk_end
.Lk:
    vbroadcastsd (%r9), %ymm1         # A(k,i) in all lanes
    vmulpd  (%rax,%r14,1), %ymm1, %ymm1   # A(k,i) * B(k, j..j+3)
    vaddpd  %ymm1, %ymm0, %ymm0
    lea     (%r9,%rdi,8), %r9         # next A row, same column  (+8*m bytes)
    lea     (%rax,%rsi,8), %rax       # next B row               (+8*n bytes)
    dec     %r10
    jnz     .Lk
.Lk_end:
    vmulpd  %ymm15, %ymm0, %ymm0      # scale by alpha
    vmovupd %ymm0, (%r13,%r14,1)      # store back into row i
    add     $32, %r14
    dec     %r8
    jnz     .Lchunk
.Lno_vec:

    # ------------------ scalar tail (n & 3 columns) ------------------
    mov     %rsi, %r8
    and     $3, %r8
    test    %r8, %r8
    jz      .Lnext_i
.Ltail:
    mov     %r12, %r9                 # r9 = &A(i+1, i)
    lea     (%r13,%rsi,8), %rax       # rax = B row (i+1) base
    vmovsd  (%r13,%r14,1), %xmm0      # acc = B(i, j)
    mov     %r15, %r10
    test    %r10, %r10
    jz      .Lks_end
.Lks:
    vmovsd  (%r9), %xmm1              # A(k,i)
    vmulsd  (%rax,%r14,1), %xmm1, %xmm1   # * B(k, j)
    vaddsd  %xmm1, %xmm0, %xmm0
    lea     (%r9,%rdi,8), %r9
    lea     (%rax,%rsi,8), %rax
    dec     %r10
    jnz     .Lks
.Lks_end:
    vmulsd  %xmm15, %xmm0, %xmm0      # scale by alpha
    vmovsd  %xmm0, (%r13,%r14,1)      # store back into row i
    add     $8, %r14
    dec     %r8
    jnz     .Ltail

.Lnext_i:
    inc     %rbx                      # i++
    jmp     .Li_loop

.Ldone:
    vzeroupper
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    ret
    .size   trmm, .-trmm

    .section .note.GNU-stack,"",@progbits
