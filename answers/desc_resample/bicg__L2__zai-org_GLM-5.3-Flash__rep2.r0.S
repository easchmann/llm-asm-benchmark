# void bicg(long m, long n, const double *A, double *s, double *q,
#           const double *p, const double *r)
#
# Computes:  s = A^T r   (length m),   q = A p   (length n)
# A is n x m, row-major: A[i*m + j].
#
# System V AMD64 calling convention:
#   rdi = m, rsi = n, rdx = A, rcx = s, r8 = q, r9 = p, stack arg: r
#
# Strategy: single pass over the rows of A.  For each row i:
#   q[i]      = dot(row_i, p)
#   s[0..m-1] += row_i * r[i]
# The vector part processes 4 doubles per iteration with AVX/FMA;
# the remainder (m % 4 elements) is handled with scalar SSE2 moves.

    .text
    .globl bicg
    .type  bicg, @function
bicg:
    push %rbx
    push %rbp
    push %r12
    push %r13
    push %r14
    push %r15
    sub  $8, %rsp                    # keep stack 16-byte aligned

    # r14 = r  (7th argument, at entry_rsp + 8; current rsp is 56 lower)
    mov  64(%rsp), %r14

    # rbx = m * 8  (size of one matrix row in bytes)
    mov  %rdi, %rbx
    shl  $3, %rbx

    # r13 = (m & ~3) * 8  (byte extent of the AVX part of a row)
    mov  %rdi, %r10
    and  $-4, %r10
    shl  $3, %r10
    mov  %r10, %r13

    # ---- zero s (output only, initial contents undefined) ----
    vxorpd %ymm5, %ymm5, %ymm5
    xor  %eax, %eax
.Lzero_vec:
    vmovupd %ymm5, (%rcx,%rax)       # 4 doubles at a time
    add  $32, %rax
    cmp  %r10, %rax
    jb   .Lzero_vec
.Lzero_tail:
    cmp  %rbx, %rax
    jae  .Lzero_done
    vmovsd %xmm5, (%rcx,%rax)        # scalar zeros for m % 4 leftovers
    add  $8, %rax
    jmp  .Lzero_tail
.Lzero_done:

    # r15 = byte offset into r (incremented by 8 each row)
    xor  %r15d, %r15d

    # ---- main loop over rows: rsi = n (counts down) ----
.Lrow:
    vxorpd %ymm1, %ymm1, %ymm1       # ymm1 = q accumulator (dot product)
    vmovsd (%r14,%r15), %xmm0        # xmm0 = r[i]
    vbroadcastsd %xmm0, %ymm0        # ymm0 = r[i] broadcast

    xor  %eax, %eax                  # byte offset within the row

.Lvec:
    vmovupd (%rdx,%rax), %ymm2       # ymm2 = A[i*m + j .. j+3]
    vmovupd (%r9,%rax), %ymm3        # ymm3 = p[j .. j+3]
    vfmadd231pd %ymm2, %ymm3, %ymm1  # acc += A * p
    vmovupd (%rcx,%rax), %ymm4       # ymm4 = s[j .. j+3]
    vfmadd231pd %ymm2, %ymm0, %ymm4  # s += A * r[i]
    vmovupd %ymm4, (%rcx,%rax)
    add  $32, %rax
    cmp  %r13, %rax
    jb   .Lvec

.Ltail:                              # scalar remainder (m % 4 elements)
    cmp  %rbx, %rax
    jae  .Ltail_done
    vmovsd (%rdx,%rax), %xmm2        # a = A[i*m + j]
    vmovsd (%r9,%rax), %xmm3         # p[j]
    vmulsd %xmm2, %xmm3, %xmm3
    vaddsd %xmm3, %xmm1, %xmm1       # acc += a * p[j]
    vmovsd (%rcx,%rax), %xmm4        # s[j]
    vmulsd %xmm0, %xmm2, %xmm2       # a * r[i]
    vaddsd %xmm2, %xmm4, %xmm4
    vmovsd %xmm4, (%rcx,%rax)        # s[j] += a * r[i]
    add  $8, %rax
    jmp  .Ltail
.Ltail_done:

    vmovsd %xmm1, (%r8)              # q[i] = dot product
    add  $8, %r8

    lea  (%rdx,%rdi,8), %rdx         # advance A to next row (m * 8 bytes)
    add  $8, %r15                    # advance r
    dec  %rsi
    jnz  .Lrow

    vzeroupper
    add  $8, %rsp
    pop  %r15
    pop  %r14
    pop  %r13
    pop  %r12
    pop  %rbp
    pop  %rbx
    ret
    .size bicg, .-bicg
