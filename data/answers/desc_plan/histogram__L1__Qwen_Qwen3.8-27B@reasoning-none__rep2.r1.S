.text
.globl histogram
.type histogram, @function

histogram:
    # Arguments (System V x86-64 ABI):
    # rdi: n
    # rsi: data
    # rdx: nbins
    # rcx: hist

    # Save arguments in caller-saved registers
    movq    %rsi, %r10      # r10 = data
    movq    %rcx, %r11      # r11 = hist
    # rdi = n
    # rdx = nbins

    # ------------------------------------------------------------------
    # Step 1: Zero out hist[0 .. nbins-1]
    # ------------------------------------------------------------------
    vpxor   %ymm0, %ymm0, %ymm0   # zero vector

    movq    %r11, %r9             # r9 = pointer into hist for zeroing
    movq    %rdx, %rax            # rax = nbins (loop counter)

    # Fast path: zero 8 elements at a time
    cmpq    $8, %rax
    jb      .Lzero_tail           # if nbins < 8, skip to tail
.Lzero_loop:
    vmovdqu %ymm0, (%r9)          # store 64 bytes of zeros
    addq    $64, %r9
    subq    $8, %rax
    cmpq    $8, %rax
    jae     .Lzero_loop
.Lzero_tail:
    # Zero remaining elements (0 to 7)
    jle     .Lzero_done
.Lzero_tail_loop:
    movq    $0, (%r9)
    addq    $8, %r9
    decq    %rax
    jg      .Lzero_tail_loop
.Lzero_done:

    # ------------------------------------------------------------------
    # Step 2: Main histogram update loop
    # hist[data[i]] += 1 for i = 0 .. n-1
    # ------------------------------------------------------------------
    # r10 = data, r11 = hist, rdi = n
    # Use rax as index, r8 to hold data[i], r9 to hold hist address

    xorq    %rax, %rax            # rax = 0

    testq   %rdi, %rdi
    jle     .Lend

.Lmain_loop:
    # rax = current index i
    # Load data[i] into r8
    movq    (%r10, %rax, 8), %r8

    # Compute hist address: hist + data[i] * 8
    leaq    (%r11, %r8, 8), %r9

    # Increment hist[data[i]] using load-add-store (faster than lock incq
    # in single-threaded context)
    movq    (%r9), %rcx
    incq    %rcx
    movq    %rcx, (%r9)

    incq    %rax
    cmpq    %rdi, %rax
    jl      .Lmain_loop

.Lend:
    ret
