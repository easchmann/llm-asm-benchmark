.text
.globl histogram
.type histogram, @function
histogram:
    # Arguments (System V AMD64 ABI):
    #   rdi = n (long)
    #   rsi = data (const long*)
    #   rdx = nbins (long)
    #   rcx = hist (long*)
    # All registers used below are caller-saved; no callee-saved registers are touched.

    movq %rdi, %r8          # r8  = n
    movq %rsi, %r9          # r9  = data
    movq %rdx, %r10         # r10 = nbins
    movq %rcx, %r11         # r11 = hist

    # Zero-initialize hist[0 .. nbins-1]
    xorq %rax, %rax
    movq %r10, %rcx         # rcx = nbins (count for rep stosq)
    movq %r11, %rdi         # rdi = hist (destination)
    rep stosq               # set hist[0..nbins-1] to 0

    # Main loop: process 4 elements per iteration
    xorq %rax, %rax         # rax = element index i
    movq %r8, %rcx          # rcx = n
    shrq $2, %rcx           # rcx = n / 4
    jz .Lremainder          # if n < 4, skip the unrolled loop

.Lloop4:
    # Load four consecutive data elements and increment corresponding bins
    movq (%r9,%rax,8), %rdx
    addq $1, (%r11,%rdx,8)
    movq 8(%r9,%rax,8), %rdx
    addq $1, (%r11,%rdx,8)
    movq 16(%r9,%rax,8), %rdx
    addq $1, (%r11,%rdx,8)
    movq 24(%r9,%rax,8), %rdx
    addq $1, (%r11,%rdx,8)

    addq $4, %rax           # advance index by 4
    decq %rcx
    jnz .Lloop4

.Lremainder:
    # Process remaining 0-3 elements
    cmpq %r8, %rax
    jge .Ldone
    movq (%r9,%rax,8), %rdx
    addq $1, (%r11,%rdx,8)
    incq %rax
    jmp .Lremainder

.Ldone:
    ret

.size histogram, .-histogram
