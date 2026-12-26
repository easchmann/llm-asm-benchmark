.section .text
.globl histogram

# void histogram(long n, const long *data, long nbins, long *hist)
# rdi = n
# rsi = data
# rdx = nbins
# rcx = hist

histogram:
    # First, initialize hist array to zeros
    # We need to zero out nbins elements of 8 bytes each
    
    # Handle edge case: if nbins <= 0, just return
    testq    rdx, rdx
    jle     .Ldone
    
    # Initialize hist to zero
    # rax will be used as loop counter for zeroing
    xorq     rax, rax
    
    # Check if we can use AVX2 for faster zeroing
    cmpq     rdx, 4
    jl      .Lzero_loop_scalar
    
    # Use AVX2 to zero: process 4 longs at a time (32 bytes)
    vpxor   ymm0, ymm0, ymm0
    xorq     rax, rax
    
.Lzero_loop_avx:
    cmpq     rax, rdx
    jge     .Lzero_done
    
    # Check if we can do a full 4-long (32-byte) write
    movq    r8, rax
    addq    r8, 4
    cmpq     r8, rdx
    jg      .Lzero_loop_scalar_init
    
    # Write 4 longs (32 bytes) using AVX
    vmovdqa ymm0, (rcx + rax*8)
    addq     rax, 4
    jmp     .Lzero_loop_avx
    
.Lzero_loop_scalar_init:
    # Fall through to scalar zeroing for remaining elements
    
.Lzero_loop_scalar:
    cmpq     rax, rdx
    jge     .Lzero_done
    
    # Zero one long
    movq     $0, (rcx + rax*8)
    incq     rax
    jmp     .Lzero_loop_scalar
    
.Lzero_done:
    # Now process the data array and increment histogram bins
    # rdi still contains n
    # rsi still contains data
    # rcx still contains hist
    
    # Check if n <= 0
    testq    rdi, rdi
    jle     .Ldone
    
    xorq     rax, rax        # rax = loop counter for data array
    
.Lhistogram_loop:
    cmpq     rax, rdi
    jge     .Ldone
    
    # Load data[i]
    movq     (rsi, rax, 8), r8
    
    # Increment hist[data[i]]
    addq     $1, (rcx, r8, 8)
    
    incq     rax
    jmp     .Lhistogram_loop
    
.Ldone:
    ret
