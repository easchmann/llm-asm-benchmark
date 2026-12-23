.section .text
.globl histogram

# void histogram(long n, const long *data, long nbins, long *hist)
# rdi = n
# rsi = data
# rdx = nbins
# rcx = hist

histogram:
    # First, initialize hist array to zeros
    testq    %rdx, %rdx
    jle     .Lhistogram_start
    
    # Initialize hist to zero
    xorq     %rax, %rax
    
    # Check if we can use AVX2 for faster zeroing
    cmpq     $4, %rdx
    jl      .Lzero_loop_scalar
    
    # Use AVX2 to zero: process 4 longs at a time (32 bytes)
    vpxor   %ymm0, %ymm0, %ymm0
    xorq     %rax, %rax
    
.Lzero_loop_avx:
    cmpq     %rdx, %rax
    jge     .Lhistogram_start
    
    # Check if we can do a full 4-long (32-byte) write
    movq    %rax, %r8
    addq    $4, %r8
    cmpq     %rdx, %r8
    jl      .Lzero_avx_write
    
    # Fall through to scalar zeroing for remaining elements
    jmp     .Lzero_loop_scalar_init
    
.Lzero_avx_write:
    # Write 4 longs (32 bytes) using AVX
    vmovdqa %ymm0, (%rcx, %rax, 8)
    addq    $4, %rax
    jmp     .Lzero_loop_avx
    
.Lzero_loop_scalar_init:
    # Fall through to scalar zeroing for remaining elements
    
.Lzero_loop_scalar:
    cmpq     %rdx, %rax
    jge     .Lhistogram_start
    
    # Zero one long
    movq     $0, (%rcx, %rax, 8)
    addq     $1, %rax
    jmp     .Lzero_loop_scalar
    
.Lhistogram_start:
    # Now process the data array and increment histogram bins
    # rdi still contains n
    # rsi still contains data
    # rcx still contains hist
    
    # Check if n <= 0
    testq    %rdi, %rdi
    jle     .Ldone
    
    xorq     %rax, %rax        # rax = loop counter for data array
    
.Lhistogram_loop:
    cmpq     %rdi, %rax
    jge     .Ldone
    
    # Load data[i]
    movq     (%rsi, %rax, 8), %r8
    
    # Increment hist[data[i]]
    addq     $1, (%rcx, %r8, 8)
    
    addq     $1, %rax
    jmp     .Lhistogram_loop
    
.Ldone:
    ret
