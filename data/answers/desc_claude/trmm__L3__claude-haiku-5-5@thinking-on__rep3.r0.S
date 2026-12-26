# void trmm(long m, long n, double alpha, const double *A, double *B)
#
# Computes B := alpha * (A^T * B), where A is m x m unit lower triangular
# (row-major, diagonal implicitly 1, entries on/above the diagonal ignored)
# and B is m x n row-major. Written in place.
#
# For row i, column j:
#   B'(i,j) = alpha * ( B(i,j) + sum_{k=i+1}^{m-1} A(k,i) * B(k,j) )
#
# Rows are processed in increasing i. Row i only reads rows k > i, which
# have not yet been overwritten, so the update is safe in place.
#
# Register use:
#   rdi = m, rsi = n, xmm0 = alpha (then ymm3 = broadcast alpha)
#   rdx = A base, rcx = B base
#   r12 = m*8 (byte stride of A rows), r13 = n*8 (byte stride of B rows)
#   r14 = i, r15 = j
#   r8  = &B(i,0)
#   r9  = pointer into A column i (A(k,i)), advanced by r12 per k
#   r10 = pointer into B row k (B(k,j)), advanced by r13 per k
#   rbx = remaining count of k values
#
# Uses AVX (vmulpd, vaddpd, vmovupd, vbroadcastsd from memory) for 4 columns
# at a time, and scalar AVX (VEX-encoded vmovsd/vmulsd/vaddsd) for the tail.
# No FMA, no AVX-512, no external calls.

    .text
    .globl trmm
    .type  trmm, @function

trmm:
    push   %rbx
    push   %r12
    push   %r13
    push   %r14
    push   %r15

    mov    %rdi, %r12
    shl    $3, %r12                # r12 = m * 8
    mov    %rsi, %r13
    shl    $3, %r13                # r13 = n * 8
    vbroadcastsd %xmm0, %ymm3      # ymm3 = alpha in all lanes

    xor    %r14, %r14              # i = 0

outer_i:
    cmp    %rdi, %r14
    jge    all_done

    # r8 = &B(i,0) = rcx + i*r13
    mov    %r14, %r8
    imul   %r13, %r8
    add    %rcx, %r8

    xor    %r15, %r15              # j = 0

# ---- vector loop: 4 columns at a time ----
vec_loop:
    lea    4(%r15), %rax
    cmp    %rsi, %rax
    ja     scal_check              # j+4 > n -> scalar tail

    vmovupd (%r8,%r15,8), %ymm0    # acc = B(i, j..j+3)

    # r9 = &A(i+1, i) = rdx + (i+1)*r12 + i*8
    mov    %r14, %r9
    imul   %r12, %r9
    add    %r12, %r9
    add    %rdx, %r9
    lea    (%r9,%r14,8), %r9

    # r10 = &B(i+1, j) = r8 + r13 + j*8
    lea    (%r8,%r13,1), %r10
    lea    (%r10,%r15,8), %r10

    # rbx = m - 1 - i  (number of k values)
    mov    %rdi, %rbx
    sub    %r14, %rbx
    dec    %rbx
    test   %rbx, %rbx
    jz     vec_k_done

vec_k:
    vbroadcastsd (%r9), %ymm1      # broadcast A(k,i)
    vmulpd (%r10), %ymm1, %ymm1    # * B(k, j..j+3)
    vaddpd %ymm1, %ymm0, %ymm0     # acc += product
    add    %r12, %r9
    add    %r13, %r10
    dec    %rbx
    jnz    vec_k

vec_k_done:
    vmulpd %ymm3, %ymm0, %ymm0     # scale by alpha
    vmovupd %ymm0, (%r8,%r15,8)    # store B(i, j..j+3)
    add    $4, %r15
    jmp    vec_loop

# ---- scalar tail: remaining columns one at a time ----
scal_check:
    cmp    %rsi, %r15
    jge    i_next

scal_loop:
    vmovsd (%r8,%r15,8), %xmm0     # acc = B(i,j)

    mov    %r14, %r9
    imul   %r12, %r9
    add    %r12, %r9
    add    %rdx, %r9
    lea    (%r9,%r14,8), %r9

    lea    (%r8,%r13,1), %r10
    lea    (%r10,%r15,8), %r10

    mov    %rdi, %rbx
    sub    %r14, %rbx
    dec    %rbx
    test   %rbx, %rbx
    jz     scal_k_done

scal_k:
    vmovsd (%r9), %xmm1
    vmulsd (%r10), %xmm1, %xmm1
    vaddsd %xmm1, %xmm0, %xmm0
    add    %r12, %r9
    add    %r13, %r10
    dec    %rbx
    jnz    scal_k

scal_k_done:
    vmulsd %xmm3, %xmm0, %xmm0     # scale by alpha
    vmovsd %xmm0, (%r8,%r15,8)
    inc    %r15
    cmp    %rsi, %r15
    jb     scal_loop

i_next:
    inc    %r14
    jmp    outer_i

all_done:
    vzeroupper
    pop    %r15
    pop    %r14
    pop    %r13
    pop    %r12
    pop    %rbx
    ret

    .size  trmm, .-trmm

    .section .note.GNU-stack,"",@progbits
