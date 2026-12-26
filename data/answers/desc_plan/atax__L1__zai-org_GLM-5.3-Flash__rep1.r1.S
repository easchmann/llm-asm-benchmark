# void atax(long m, long n, const double *A, const double *x, double *y, double *tmp)
# AT&T syntax, System V AMD64, uses AVX/AVX2 (no AVX-512, no FMA).
#
# Register roles during main work:
#   r15 = n (element count)
#   rsi = n_vec = n & ~3     (vector loop bound, elements)
#   rbx = A row base pointer (advances 8*n bytes per row)
#   rbp = x
#   r12 = y
#   r13 = tmp
#   r14 = row index i (index into tmp)
#   rdi = rows remaining (decrementing)
#   rcx = inner loop element index / r10 = tail element counter
#   ymm0/ymm1 temps, ymm2 dot accumulator, ymm4 broadcast tmp[i], xmm5 scalar tail acc

    .text
    .globl atax
    .type atax, @function
atax:
    push %rbx
    push %rbp
    push %r12
    push %r13
    push %r14
    push %r15
    sub $8, %rsp                     # keep rsp 16-byte aligned

    # Save arguments (rdi = m stays put)
    mov %rsi, %r15                   # n
    mov %rcx, %rbp                   # x
    mov %r8,  %r12                   # y
    mov %r9,  %r13                   # tmp
    mov %rdx, %rbx                   # A
    xor %r14d, %r14d                 # i = 0

    # Vector loop bound: n_vec = n & ~3
    mov %r15, %rsi
    and $-4, %rsi

    # ---------------- Phase 0: zero y[0..n-1] ----------------
    vxorpd %ymm1, %ymm1, %ymm1       # full zero vector (low lane zero, for tail)
    xor %eax, %eax                   # j = 0
    mov %rsi, %rcx
    shr $2, %rcx                     # number of full 4-element blocks
    test %rcx, %rcx
    jz  .Lzero_tail
.Lzero_vec:
    vmovupd %ymm1, (%r12,%rax,8)     # y[j..j+3] = 0
    add $4, %rax
    dec %rcx
    jnz .Lzero_vec
.Lzero_tail:
    mov %r15, %r10
    and $3, %r10                     # n mod 4 tail elements
    test %r10, %r10
    jz  .Lzero_done
    # rax == n_vec here in all cases (either 0 when n<4, or 4*(n/4))
.Lzero_sc:
    vmovsd %xmm1, (%r12,%rax,8)      # y[j] = 0
    inc %rax
    dec %r10
    jnz .Lzero_sc
.Lzero_done:

    # ---------------- Phase 1: row loop ----------------
.Lrow:
    # ---- 1a: tmp[i] = sum_j A[i][j]*x[j] ----
    vxorpd %ymm2, %ymm2, %ymm2       # vector accumulator
    vxorpd %xmm5, %xmm5, %xmm5       # scalar tail accumulator
    xor %ecx, %ecx                   # j = 0
.Ldot_vec:
    cmp %rsi, %rcx
    jae .Ldot_tailprep
    vmovupd (%rbx,%rcx,8), %ymm0     # A[i][j..j+3]
    vmovupd (%rbp,%rcx,8), %ymm1     # x[j..j+3]
    vmulpd %ymm1, %ymm0, %ymm0       # ymm0 = A * x
    vaddpd %ymm0, %ymm2, %ymm2
    add $4, %rcx
    jmp .Ldot_vec
.Ldot_tailprep:
    mov %r15, %r10
    and $3, %r10
    test %r10, %r10
    jz  .Lreduce
    # rcx == n_vec here
.Ldot_sc:
    vmovsd (%rbx,%rcx,8), %xmm0      # A[i][j]
    vmulsd (%rbp,%rcx,8), %xmm0, %xmm0
    vaddsd %xmm0, %xmm5, %xmm5
    inc %rcx
    dec %r10
    jnz .Ldot_sc
.Lreduce:
    # Horizontal sum of the 4 lanes of ymm2
    vextractf128 $1, %ymm2, %xmm0
    vaddpd %xmm0, %xmm2, %xmm2       # (v0+v2, v1+v3)
    vhaddpd %xmm2, %xmm2, %xmm2      # both lanes = total
    vaddsd %xmm5, %xmm2, %xmm2       # add scalar tail
    vmovsd %xmm2, (%r13,%r14,8)      # tmp[i] = dot product
    vbroadcastsd (%r13,%r14,8), %ymm4

    # ---- 1b: y[j] += A[i][j] * tmp[i] for all j ----
    xor %ecx, %ecx                   # restart at j = 0 (row base still in rbx)
.Lupd_vec:
    cmp %rsi, %rcx
    jae .Lupd_tailprep
    vmovupd (%rbx,%rcx,8), %ymm0     # A[i][j..j+3] (fresh load of the row)
    vmovupd (%r12,%rcx,8), %ymm1     # y[j..j+3]
    vmulpd %ymm4, %ymm0, %ymm0       # ymm0 = A * tmp[i]
    vaddpd %ymm0, %ymm1, %ymm1
    vmovupd %ymm1, (%r12,%rcx,8)
    add $4, %rcx
    jmp .Lupd_vec
.Lupd_tailprep:
    mov %r15, %r10
    and $3, %r10
    test %r10, %r10
    jz  .Lrow_end
    # rcx == n_vec here
.Lupd_sc:
    vmovsd (%rbx,%rcx,8), %xmm0      # A[i][j]
    vmulsd %xmm4, %xmm0, %xmm0       # * tmp[i]  (low lane of ymm4)
    vaddsd (%r12,%rcx,8), %xmm0, %xmm0
    vmovsd %xmm0, (%r12,%rcx,8)
    inc %rcx
    dec %r10
    jnz .Lupd_sc
.Lrow_end:
    inc %r14                         # i++
    lea (%rbx,%r15,8), %rbx          # rbx += 8*n bytes (next row of A)
    dec %rdi                         # rows--
    jnz .Lrow

    add $8, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbp
    pop %rbx
    ret
    .size atax, .-atax
