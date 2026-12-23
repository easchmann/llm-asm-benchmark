.text
.globl histogram
# void histogram(long n, const long *data, long nbins, long *hist)
# System V AMD64 calling convention:
#   rdi = n, rsi = data, rdx = nbins, rcx = hist
histogram:
    # Preserve callee-saved registers we use
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14

    # Move arguments to callee-saved / durable registers
    movq    %rdi, %rbx      # n
    movq    %rsi, %r12      # data
    movq    %rdx, %r13      # nbins
    movq    %rcx, %r14      # hist

    # -------- Zero hist[0 .. nbins-1] --------
    vpxor   %ymm0, %ymm0, %ymm0      # all-zero vector (4 longs)
    movq    %r13, %rax
    movq    %rax, %rcx
    shrq    $2, %rcx                 # blocks = nbins / 4
    xorl    %r8d, %r8d               # block index = 0
    testq   %rcx, %rcx
    jz      .Lzero_rem

.Lzero_loop:
    # Store 4 zero longs (32 bytes) at hist + block*32
    vmovdqu %ymm0, (%r14,%r8,32)
    incq    %r8
    cmpq    %rcx, %r8
    jl      .Lzero_loop

.Lzero_rem:
    # Handle remaining 0-3 longs
    movq    %r13, %rax
    andq    $3, %rax                 # rem = nbins % 4
    leaq    (%r14,%r8,32), %rdi      # pointer past full blocks
    testq   %rax, %rax
    jz      .Lzero_done
    movq    $0, (%rdi)               # rem >= 1
    cmpq    $1, %rax
    jle     .Lzero_done
    movq    $0, 8(%rdi)              # rem >= 2
    cmpq    $2, %rax
    jle     .Lzero_done
    movq    $0, 16(%rdi)             # rem >= 3

.Lzero_done:

    # -------- Main counting loop --------
    testq   %rbx, %rbx
    jz      .Ldone
    xorl    %r8d, %r8d               # i = 0

.Ldata_loop:
    # load data[i]
    movq    (%r12,%r8,8), %r9        # r9 = data[i]
    # compute &hist[data[i]]
    leaq    (%r14,%r9,8), %rax
    incq    (%rax)                   # hist[data[i]]++
    incq    %r8
    cmpq    %rbx, %r8
    jl      .Ldata_loop

.Ldone:
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret
