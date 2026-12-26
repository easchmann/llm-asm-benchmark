# void atax(long m, long n, const double *A, const double *x, double *y, double *tmp)
# System V AMD64: m=%rdi  n=%rsi  A=%rdx  x=%rcx  y=%r8  tmp=%r9
# A is m x n row-major. Computes:
#   y[*] = 0
#   for i in 0..m-1:
#     tmp[i] = sum_j A[i][j]*x[j]
#     y[j]  += A[i][j]*tmp[i]
# Uses only SSE2/AVX instructions (no FMA, no AVX-512). No function calls.

    .section .text
    .globl atax
    .type atax, @function
    .p2align 4
atax:
    push %rbx
    push %rbp
    push %r12
    push %r13
    push %r14
    push %r15

    mov    %rdi, %rbx          # rbx = m (rows remaining)
    mov    %rsi, %rbp          # rbp = n
    mov    %rdx, %r12          # r12 = A (advance by n*8 per row)
    mov    %rcx, %r13          # r13 = x
    mov    %r8,  %r14          # r14 = y
    mov    %r9,  %r15          # r15 = tmp (advance by 8 per row)
    shl    $3,   %rsi          # rsi = n*8 (row stride in bytes)

    # ================= zero y[0..n-1] =================
    vpxor  %ymm0, %ymm0, %ymm0
    mov    %r14, %rcx
    mov    %rbp, %rax
    shr    $2,   %rax          # 4-double blocks
    jz     .Lzt_check
.Lz_vec:
    vmovupd %ymm0, (%rcx)
    add    $32,  %rcx
    dec    %rax
    jnz    .Lz_vec
.Lzt_check:
    mov    %rbp, %rax
    and    $3,   %rax
    jz     .Lz_done
.Lz_tail:
    vmovsd %xmm0, (%rcx)
    add    $8,   %rcx
    dec    %rax
    jnz    .Lz_tail
.Lz_done:

    test   %rbx, %rbx
    jz     .Lend

# ================= main loop over rows =================
.Lrow:
    # ---- tmp[i] = sum_j A[i][j] * x[j] ----
    mov    %rbp, %rax
    shr    $2,   %rax          # rax = number of 4-double blocks (B)
    mov    %rax, %rdx
    shr    $1,   %rax          # rax = pairs of blocks
    and    $1,   %edx          # rdx = leftover block flag
    xor    %ecx, %ecx          # rcx = byte offset into row
    vpxor  %ymm1, %ymm1, %ymm1 # vector accumulators
    vpxor  %ymm2, %ymm2, %ymm2
    vpxor  %xmm3, %xmm3, %xmm3 # scalar tail accumulator
    test   %rax, %rax
    jz     .Ld_one
.Ld_pair:
    vmovupd (%r12,%rcx), %ymm5
    vmulpd  (%r13,%rcx), %ymm5, %ymm5
    vaddpd  %ymm5, %ymm1, %ymm1
    vmovupd 32(%r12,%rcx), %ymm6
    vmulpd  32(%r13,%rcx), %ymm6, %ymm6
    vaddpd  %ymm6, %ymm2, %ymm2
    add     $64, %rcx
    dec     %rax
    jnz     .Ld_pair
.Ld_one:
    test   %rdx, %rdx
    jz     .Ld_tailpre
    vmovupd (%r12,%rcx), %ymm5
    vmulpd  (%r13,%rcx), %ymm5, %ymm5
    vaddpd  %ymm5, %ymm1, %ymm1
    add    $32,  %rcx
.Ld_tailpre:
    mov    %rbp, %rax
    and    $3,   %rax
    jz     .Ld_reduce
.Ld_tail:
    vmovsd (%r12,%rcx), %xmm5
    vmulsd (%r13,%rcx), %xmm5, %xmm5
    vaddsd %xmm5, %xmm3, %xmm3
    add    $8,   %rcx
    dec    %rax
    jnz    .Ld_tail
.Ld_reduce:
    vaddpd        %ymm2, %ymm1, %ymm1
    vextractf128  $1,  %ymm1, %xmm2
    vaddpd        %xmm2, %xmm1, %xmm1
    vpermilpd     $1,  %xmm1, %xmm2
    vaddsd        %xmm2, %xmm1, %xmm1
    vaddsd        %xmm3, %xmm1, %xmm1
    vmovsd %xmm1, (%r15)       # tmp[i] = row . x
    vbroadcastsd (%r15), %ymm4 # broadcast tmp[i] to all lanes
    add    $8,   %r15

    # ---- y[j] += A[i][j] * tmp[i] ----
    xor    %ecx, %ecx          # rcx = byte offset into row
    mov    %rbp, %rax
    shr    $2,   %rax
    mov    %rax, %rdx
    shr    $1,   %rax
    and    $1,   %edx
    test   %rax, %rax
    jz     .Lu_one
.Lu_pair:
    vmovupd (%r12,%rcx), %ymm5
    vmulpd  %ymm4, %ymm5, %ymm5
    vmovupd (%r14,%rcx), %ymm6
    vaddpd  %ymm5, %ymm6, %ymm6
    vmovupd %ymm6, (%r14,%rcx)
    vmovupd 32(%r12,%rcx), %ymm7
    vmulpd  %ymm4, %ymm7, %ymm7
    vmovupd 32(%r14,%rcx), %ymm8
    vaddpd  %ymm7, %ymm8, %ymm8
    vmovupd %ymm8, 32(%r14,%rcx)
    add     $64, %rcx
    dec     %rax
    jnz     .Lu_pair
.Lu_one:
    test   %rdx, %rdx
    jz     .Lu_tailpre
    vmovupd (%r12,%rcx), %ymm5
    vmulpd  %ymm4, %ymm5, %ymm5
    vmovupd (%r14,%rcx), %ymm6
    vaddpd  %ymm5, %ymm6, %ymm6
    vmovupd %ymm6, (%r14,%rcx)
    add    $32,  %rcx
.Lu_tailpre:
    mov    %rbp, %rax
    and    $3,   %rax
    jz     .Lnext_row
.Lu_tail:
    vmovsd (%r12,%rcx), %xmm5
    vmulsd %xmm4, %xmm5, %xmm5    # low lane of ymm4 == tmp[i]
    vmovsd (%r14,%rcx), %xmm6
    vaddsd %xmm5, %xmm6, %xmm6
    vmovsd %xmm6, (%r14,%rcx)
    add    $8,   %rcx
    dec    %rax
    jnz    .Lu_tail
.Lnext_row:
    add    %rsi, %r12             # advance A to next row
    dec    %rbx
    jnz    .Lrow

.Lend:
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbp
    pop %rbx
    ret

    .size atax, .-atax
    .section .note.GNU-stack,"",@progbits
