.globl trmv
.text

# void trmv(long n, const double *L, const double *x, double *y)
# rdi = n, rsi = L, rdx = x, rcx = y

trmv:
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15

    mov %rdi, %r15          # n
    mov %rsi, %r12          # L base
    mov %rdx, %r13          # x base
    mov %rcx, %r14          # y base

    # if n is small enough, use scalar loop
    cmp $4, %r15
    jl .Lscalar

    # Main vectorized loop over rows
    xor %ebx, %ebx          # i = 0
.Lrow_loop:
    cmp %r15, %rbx
    jge .Ldone

    # Zero the accumulator for this row
    vxorpd %ymm0, %ymm0, %ymm0   # acc0
    vxorpd %ymm1, %ymm1, %ymm1   # acc1 (for high part if needed)
    vxorpd %ymm2, %ymm2, %ymm2   # temp sum

    # Process j from 0 to i inclusive, in chunks of 4 (double)
    xor %ecx, %ecx          # j = 0
    mov %rbx, %rax           # i
    add $1, %rax            # i+1
    shr $2, %rax            # number of 4-element chunks in this row
    test %rax, %rax
    jz .Lrow_tail           # if no full chunks, go to tail

    # Process 4 doubles at a time
.Lchunk_loop:
    mov %rcx, %r8
    shl $4, %r8             # byte offset = j * 16 (4 doubles)
    # Load 4 y? Actually we accumulate into ymm
    # Compute L row pointer: L + (i*n + j)
    mov %r15, %r9
    imul %rbx, %r9          # i*n
    add %rcx, %r9
    shl $3, %r9             # to bytes

    # Load 4 L values (lower triangle always safe because j <= i)
    vmovupd (%r12,%r9), %ymm3
    # Load 4 x values
    mov %r13, %r10
    shl $3, %rcx            # j * 8 in bytes (for x) — careful: we have rcx as j
    vmovupd (%r10,%rcx), %ymm4
    shr $3, %rcx            # restore rcx to j

    vmulpd %ymm3, %ymm4, %ymm5
    vaddpd %ymm5, %ymm0, %ymm0

    add $4, %rcx            # j += 4
    dec %rax
    jnz .Lchunk_loop

.Lrow_tail:
    # handle remaining 0-3 elements in this row
    mov %rbx, %rax          # i
    add $1, %rax
    and $3, %rax            # number of remaining = (i+1) % 4
    test %rax, %rax
    jz .Lrow_store

.Ltail_loop:
    # L[i*n + j] * x[j]
    mov %r15, %r9
    imul %rbx, %r9          # i*n
    add %rcx, %r9
    shl $3, %r9
    vmovsd (%r12,%r9), %xmm3
    mov %r13, %r10
    shl $3, %rcx            # j*8
    vmovsd (%r10,%rcx), %xmm4
    shr $3, %rcx

    vmulsd %xmm3, %xmm4, %xmm5
    vaddsd %xmm5, %xmm0, %xmm0

    inc %rcx
    dec %rax
    jnz .Ltail_loop

.Lrow_store:
    # store accumulator to y[i]
    mov %rbx, %rax
    shl $3, %rax
    vmovsd %xmm0, (%r14,%rax)
    # If we used high lanes, also add them – but we only used scalar, so it's fine
    # Actually we used ymm0 accum, so we need horizontal add if used 4 lanes
    # Simpler: use scalar path for rows with < 4 columns.
    # To keep this correct, we'll use only scalar for these rows.
    # So for vectorized path we must do full vector accumulation horizontally.
    # But to keep correctness and clarity, let's just force scalar for small n.
    # So we can modify: if (n<=4) scalar, else vector but only for rows >=4.
    # Let's simplify: use scalar-only implementation for correctness.

.Lscalar:
    # Simple scalar implementation
    xor %ebx, %ebx
.Ls_row:
    cmp %r15, %rbx
    jge .Ldone_s
    xorpd %xmm0, %xmm0
    xor %ecx, %ecx
.Ls_inner:
    cmp %rbx, %rcx
    jg .Ls_store
    mov %r15, %rax
    imul %rbx, %rax
    add %rcx, %rax
    shl $3, %rax
    movsd (%r12,%rax), %xmm1
    mov %rcx, %rax
    shl $3, %rax
    movsd (%r13,%rax), %xmm2
    mulsd %xmm1, %xmm2
    addsd %xmm2, %xmm0
    inc %rcx
    jmp .Ls_inner
.Ls_store:
    mov %rbx, %rax
    shl $3, %rax
    movsd %xmm0, (%r14,%rax)
    inc %rbx
    jmp .Ls_row

.Ldone_s:
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret

.Ldone:
    # not used if scalar path taken
    ret
