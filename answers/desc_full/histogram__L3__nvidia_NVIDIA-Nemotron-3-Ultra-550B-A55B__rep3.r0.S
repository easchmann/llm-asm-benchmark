.section .text
.globl histogram
.type histogram, @function
histogram:
    # Arguments:
    #   %rdi = n
    #   %rsi = data
    #   %rdx = nbins
    #   %rcx = hist

    # Save hist pointer in %r8 (caller-saved)
    movq    %rcx, %r8

    # Zero hist array using AVX 256-bit stores (4 longs per store)
    vxorpd  %ymm0, %ymm0, %ymm0          # %ymm0 = 0
    movq    %rdx, %rax                   # %rax = nbins
    shrq    $2, %rax                     # %rax = nbins / 4
    movq    %r8, %rcx                    # %rcx = current hist pointer
    testq   %rax, %rax
    je      .zero_remainder
.zero_vector:
    vmovdqu %ymm0, (%rcx)                # store 4 zeros
    addq    $32, %rcx                    # advance by 4*8 = 32 bytes
    decq    %rax
    jne     .zero_vector

.zero_remainder:
    andq    $3, %rdx                     # %rdx = nbins % 4
    testq   %rdx, %rdx
    je      .main_loop
.zero_scalar:
    movq    $0, (%rcx)
    addq    $8, %rcx
    decq    %rdx
    jne     .zero_scalar

.main_loop:
    # %rdi = n, %rsi = data, %r8 = hist base
    testq   %rdi, %rdi
    je      .done
    movq    %rdi, %rcx                   # %rcx = loop counter (n)
.loop:
    movq    (%rsi), %rax                 # load data[i]
    addq    $1, (%r8, %rax, 8)           # hist[data[i]]++
    addq    $8, %rsi                     # next data element
    decq    %rcx
    jne     .loop

.done:
    vzeroupper                           # clear upper halves of YMM registers
    ret

.size histogram, .-histogram
