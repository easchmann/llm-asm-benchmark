# void trmv(long n, const double *L, const double *x, double *y)
# y[i] = sum_{j=0..i} L[i][j] * x[j], L row-major, lower triangle only.
# GNU assembler, AT&T syntax, System V x86-64. Uses AVX, no calls.

# Bug fix vs. previous version: the previous code used rbx both as the
# inner-loop L element pointer AND as the row base advanced by 8*n at the
# end of each row. The inner loops already advance the pointer by 8*(i+1)
# bytes per row, so adding 8*n as well over-advanced rbx by 8*(i+1) bytes,
# making every row after row 0 read a shifted (wrong) L row. Fixed by
# keeping rbx as the pure row base and using a separate running element
# pointer (rsi, free after argument setup) that is re-initialized from the
# row base at the top of every row.

    .text
    .globl trmv
    .type  trmv, @function
trmv:
    # args: rdi = n, rsi = L, rdx = x, rcx = y
    push    %rbx
    push    %rbp
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    # register roles:
    #   rdi = n (row loop limit, never modified)
    #   rbx = row base &L[i][0] (advanced by 8*n per row)
    #   rsi = running L element pointer within the current row
    #   rbp = scalar tail counter t
    #   r12 = running y write pointer
    #   r13 = row stride in bytes = 8*n (64-bit, may exceed 32 bits)
    #   r14 = saved x base pointer
    #   r15 = row index i
    #   rdx = running x pointer (reset from r14 each row)
    #   rcx, rax = temporaries
    mov     %rdi, %r13          # r13 = n
    shl     $3, %r13            # r13 = 8*n bytes (row stride)
    mov     %rsi, %rbx          # rbx = &L[0][0] (row base only)
    mov     %rdx, %r14          # r14 = saved x base pointer
    mov     %rcx, %r12          # r12 = &y[0], running write pointer
    xor     %r15d, %r15d        # r15 = row index i = 0

.Lrow_loop:
    # --- start row i: number of elements m = i+1 ---
    mov     %r14, %rdx          # rdx = x base for this row (j = 0)
    mov     %rbx, %rsi          # rsi = &L[i][0] (running element pointer)
    vpxor   %xmm0, %xmm0, %xmm0 # zero accumulator (zeroes full ymm0)

    lea     1(%r15), %rax       # rax = m = i+1
    mov     %rax, %rbp
    and     $3, %rbp            # rbp = t = m & 3 (scalar tail count)
    shr     $2, %rax            # rax = p = m >> 2 (vector iterations)
    mov     %rax, %rcx          # rcx = countdown for vector loop

    test    %rcx, %rcx
    jz      .Lreduce

.Lvec_loop:
    vmovupd (%rsi), %ymm1       # L[i][j..j+3]
    vmovupd (%rdx), %ymm2       # x[j..j+3]
    vmulpd  %ymm2, %ymm1, %ymm3 # ymm3 = L * x
    vaddpd  %ymm3, %ymm0, %ymm0 # ymm0 += ymm3
    add     $32, %rsi
    add     $32, %rdx
    dec     %rcx
    jnz     .Lvec_loop

.Lreduce:
    # horizontal reduction of ymm0 into xmm0 lane 0
    # (harmless when p == 0: ymm0 is all zeros, result stays 0.0)
    vextractf128 $1, %ymm0, %xmm1   # high 2 lanes
    vaddpd  %xmm1, %xmm0, %xmm0     # lanes: {a0+a2, a1+a3}
    vpermilpd $1, %xmm0, %xmm1      # swap the two doubles
    vaddsd  %xmm1, %xmm0, %xmm0     # full sum in xmm0 lane 0

    # --- scalar tail: t elements, j = 4*p .. i ---
    test    %rbp, %rbp
    jz      .Lstore

.Ltail_loop:
    vmovsd  (%rdx), %xmm1       # x[j]
    vmovsd  (%rsi), %xmm2       # L[i][j]
    vmulsd  %xmm1, %xmm2, %xmm2
    vaddsd  %xmm2, %xmm0, %xmm0
    add     $8, %rsi
    add     $8, %rdx
    dec     %rbp
    jnz     .Ltail_loop

.Lstore:
    vmovsd  %xmm0, (%r12)       # y[i] = dot product

    add     %r13, %rbx          # advance row base to &L[i+1][0]
                                # (rsi is left past the row end and
                                #  re-initialized from rbx next row)
    add     $8, %r12            # next y element
    inc     %r15                # i++
    cmp     %rdi, %r15
    jne     .Lrow_loop

    vzeroupper                  # tidy ymm state before returning
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbp
    pop     %rbx
    ret
    .size trmv, .-trmv
