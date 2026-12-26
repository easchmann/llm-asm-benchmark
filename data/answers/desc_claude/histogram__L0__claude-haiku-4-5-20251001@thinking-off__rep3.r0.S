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
    test    rdx, rdx
    jle     .Ldone
    
    # Initialize hist to zero
    # rax will be used as loop counter for zeroing
    xor     rax, rax
    
    # Check if we can use AVX2 for faster zeroing
    cmp     rdx, 4
    jl      .Lzero_loop_scalar
    
    # Use AVX2 to zero: process 4 longs at a time (32 bytes)
    vpxor   ymm0, ymm0, ymm0
    xor     rax, rax
    
.Lzero_loop_avx:
    cmp     rax, rdx
    jge     .Lzero_done
    
    # Check if we can do a full 4-long (32-byte) write
    lea     r8, [rax + 4]
    cmp     r8, rdx
    jg      .Lzero_loop_scalar_init
    
    # Write 4 longs (32 bytes) using AVX
    vmovdqa [rcx + rax*8], ymm0
    add     rax, 4
    jmp     .Lzero_loop_avx
    
.Lzero_loop_scalar_init:
    # Fall through to scalar zeroing for remaining elements
    
.Lzero_loop_scalar:
    cmp     rax, rdx
    jge     .Lzero_done
    
    # Zero one long
    mov     qword [rcx + rax*8], 0
    inc     rax
    jmp     .Lzero_loop_scalar
    
.Lzero_done:
    # Now process the data array and increment histogram bins
    # rdi still contains n
    # rsi still contains data
    # rcx still contains hist
    
    # Check if n <= 0
    test    rdi, rdi
    jle     .Ldone
    
    xor     rax, rax        # rax = loop counter for data array
    
.Lhistogram_loop:
    cmp     rax, rdi
    jge     .Ldone
    
    # Load data[i]
    mov     r8, [rsi + rax*8]
    
    # Increment hist[data[i]]
    add     qword [rcx + r8*8], 1
    
    inc     rax
    jmp     .Lhistogram_loop
    
.Ldone:
    ret
