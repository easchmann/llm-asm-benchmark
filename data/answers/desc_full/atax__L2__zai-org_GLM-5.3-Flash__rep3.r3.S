# atax: y = A^T (A x)
# void atax(long m, long n, const double *A, const double *x, double *y, double *tmp)
# A is m x n row-major: A[i*n + j]. tmp holds the intermediate A x (length m).
# Only SSE2/AVX (VEX encoding) is used; no AVX2-only instructions.

    .text
    .globl atax
    .type atax, @function
    .p2align 4
atax:
    # System V: rdi=m rsi=n rdx=A rcx=x r8=y r9=tmp
    push %rbx
    push %rbp
    push %r12
    push %r13
    push %r14
    push %r15

    mov %rdi, %rbx          # rbx = m
    mov %rsi, %rbp          # rbp = n
    mov %rdx, %r12          # r12 = A
    mov %rcx, %r13          # r13 = x
    mov %r8,  %r14          # r14 = y
    mov %r9,  %r15          # r15 = tmp (base)

    # ------------------------------------------------------------------
    # Phase 1: tmp[i] = sum_j A[i*n+j] * x[j]   (dot product of row i with x)
    # ------------------------------------------------------------------
    mov %r15, %r9           # r9 = write pointer into tmp
    mov %r12, %rdx          # rdx = pointer to current row of A
    xor %r10d, %r10d        # r10 = i = 0
.Lp1_row:
    vxorpd %ymm0, %ymm0, %ymm0      # accumulator, 4 lanes
    xor %ecx, %ecx                  # rcx = j = 0
.Lp1_vec:
    mov %rcx, %rax
    add $4, %rax
    cmp %rbp, %rax
    jg .Lp1_tail                    # fewer than 4 elements left
    vmovupd (%r13,%rcx,8), %ymm1    # x[j..j+3]
    vmovupd (%rdx,%rcx,8), %ymm2    # A[i][j..j+3]
    vmulpd %ymm1, %ymm2, %ymm2
    vaddpd %ymm2, %ymm0, %ymm0
    add $4, %rcx
    jmp .Lp1_vec
.Lp1_tail:
    cmp %rbp, %rcx
    jge .Lp1_hsum
    # scalar tail (accumulates into lane 0, which is included in the hsum)
    vmovsd (%r13,%rcx,8), %xmm1     # x[j]
    vmulsd (%rdx,%rcx,8), %xmm1, %xmm1
    vaddsd %xmm1, %xmm0, %xmm0
    add $1, %rcx
    jmp .Lp1_tail
.Lp1_hsum:
    # Horizontal sum of all 4 lanes of ymm0.
    # First combine the two 128-bit halves, then do a single in-lane hadd.
    vextractf128 $1, %ymm0, %xmm1   # xmm1 = (l2, l3)
    vaddpd %xmm1, %xmm0, %xmm0      # xmm0 = (l0+l1, l2+l3)
    vhaddpd %xmm0, %xmm0, %xmm0     # low 64 bits = (l0+l1)+(l2+l3) = full sum
    vmovsd %xmm0, (%r9)             # tmp[i]
    add $8, %r9
    lea (%rdx,%rbp,8), %rdx         # next row: += n*8
    add $1, %r10
    cmp %rbx, %r10
    jl .Lp1_row

    # ------------------------------------------------------------------
    # Zero y[0..n-1] (y is output only, initial contents undefined)
    # ------------------------------------------------------------------
    vxorpd %ymm0, %ymm0, %ymm0
    xor %ecx, %ecx
.Lz_vec:
    mov %rcx, %rax
    add $4, %rax
    cmp %rbp, %rax
    jg .Lz_tail
    vmovupd %ymm0, (%r14,%rcx,8)
    add $4, %rcx
    jmp .Lz_vec
.Lz_tail:
    cmp %rbp, %rcx
    jge .Lz_done
    vmovsd %xmm0, (%r14,%rcx,8)
    add $1, %rcx
    jmp .Lz_tail
.Lz_done:

    # ------------------------------------------------------------------
    # Phase 2: y[j] = sum_i tmp[i] * A[i*n+j]
    # Process 4 columns at a time (contiguous in memory within a row).
    # ------------------------------------------------------------------
    xor %r10d, %r10d        # r10 = j0 = 0
.Lp2_j:
    mov %r10, %rax
    add $4, %rax
    cmp %rbp, %rax
    jg .Lp2_tailcols        # fewer than 4 columns left

    vxorpd %ymm0, %ymm0, %ymm0      # acc: lane k = sum for column j0+k
    mov %r15, %rdx                  # rdx = &tmp[0]
    lea (%r12,%r10,8), %rsi         # rsi = &A[0][j0]
    xor %ecx, %ecx                  # rcx = i = 0
.Lp2_i:
    cmp %rbx, %rcx
    jge .Lp2_store
    # Broadcast tmp[i] to all 4 lanes using AVX1-only instructions
    # (vbroadcastsd m64 -> ymm is AVX2 and would not be allowed).
    vmovddup (%rdx), %xmm1                 # xmm1 = {tmp[i], tmp[i]}
    vinsertf128 $1, %xmm1, %ymm1, %ymm1    # ymm1 = {t, t, t, t}
    vmovupd (%rsi), %ymm2                  # A[i][j0..j0+3]
    vmulpd %ymm1, %ymm2, %ymm2
    vaddpd %ymm2, %ymm0, %ymm0
    add $8, %rdx
    lea (%rsi,%rbp,8), %rsi                # next row: += n*8
    add $1, %rcx
    jmp .Lp2_i
.Lp2_store:
    # lane k holds y[j0+k]; store all 4 doubles at once
    vmovupd %ymm0, (%r14,%r10,8)
    add $4, %r10
    jmp .Lp2_j

    # Remaining columns (n % 4), scalar:
.Lp2_tailcols:
.Lp2_tcol:
    cmp %rbp, %r10
    jge .Ldone
    vxorpd %xmm0, %xmm0, %xmm0
    mov %r15, %rdx                  # rdx = &tmp[0]
    lea (%r12,%r10,8), %rsi         # rsi = &A[0][j]
    xor %ecx, %ecx                  # rcx = i = 0
.Lp2_ti:
    cmp %rbx, %rcx
    jge .Lp2_ts
    vmovsd (%rdx), %xmm1            # tmp[i]
    vmulsd (%rsi), %xmm1, %xmm1     # * A[i][j]
    vaddsd %xmm1, %xmm0, %xmm0
    add $8, %rdx
    lea (%rsi,%rbp,8), %rsi
    add $1, %rcx
    jmp .Lp2_ti
.Lp2_ts:
    vmovsd %xmm0, (%r14,%r10,8)     # y[j]
    add $1, %r10
    jmp .Lp2_tcol

.Ldone:
    vzeroupper
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbp
    pop %rbx
    ret

    .size atax, .-atax

    .section .note.GNU-stack,"",@progbits
