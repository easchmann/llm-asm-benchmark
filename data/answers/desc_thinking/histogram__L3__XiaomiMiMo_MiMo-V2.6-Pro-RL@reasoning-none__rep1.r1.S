# histogram(long n, const long *data, long nbins, long *hist)
# SysV ABI: rdi=n, rsi=data, rdx=nbins, rcx=hist

.globl histogram
.text
histogram:
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    # r15 will be used too
    pushq %r15

    # Set up registers
    movq %rdi, %r8          # r8  = remaining count n
    movq %rsi, %r9          # r9  = current data pointer
    movq %rdx, %r10         # r10 = nbins
    movq %rcx, %r11         # r11 = hist base pointer

    # --------------------
    # Zero out hist[0..nbins-1]
    # --------------------
    movq %r11, %rdi         # rdi = hist ptr (working)
    movq %r10, %rcx         # rcx = nbins (working count)
    vpxor  %ymm0, %ymm0, %ymm0

    # Try to zero 4 qwords (32 bytes) at a time
    cmpq $4, %rcx
    jb .Lz_scalar

.Lz_avx:
    vmovdqu %ymm0, (%rdi)
    addq $32, %rdi
    subq $4, %rcx
    cmpq $4, %rcx
    jae .Lz_avx

.Lz_scalar:
    testq %rcx, %rcx
    jz .Lz_done
.Lz_s_loop:
    movq $0, (%rdi)
    addq $8, %rdi
    decq %rcx
    jnz .Lz_s_loop
.Lz_done:

    # --------------------
    # Count occurrences
    # --------------------
    testq %r8, %r8
    jz .Lend

.Lcount:
    movq (%r9), %rax            # rax = data[i]
    leaq (%r11, %rax, 8), %rdi  # rdi = &hist[data[i]]
    incq (%rdi)                 # hist[data[i]]++
    addq $8, %r9
    decq %r8
    jnz .Lcount

.Lend:
    # zero upper ymm to avoid AVX-SSE transition penalties
    vzeroupper

    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    ret
