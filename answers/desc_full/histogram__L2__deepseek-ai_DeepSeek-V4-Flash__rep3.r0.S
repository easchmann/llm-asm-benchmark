.globl histogram
.type histogram, @function

# void histogram(long n, const long *data, long nbins, long *hist)
# rdi = n, rsi = data, rdx = nbins, rcx = hist
# note: System V: n in rdi, data in rsi, nbins in rdx, hist in rcx

histogram:
    # Clear hist array
    xor     eax, eax
    mov     r8, rcx
    mov     r9, rdx
    test    r9, r9
    jle     .Ldone
    shl     r9, 3                  # nbins * 8 bytes
    xor     edx, edx
.Lzero_loop:
    mov     QWORD PTR [r8+rdx], rax
    add     rdx, 8
    cmp     rdx, r9
    jl      .Lzero_loop

    # If n <= 0, return
    test    rdi, rdi
    jle     .Ldone

    # Handle small n with scalar loop
    cmp     rdi, 16
    jb      .Lscalar

    # Vectorized main loop using AVX2
    # Process 4 bins per iteration (4 long values)
    mov     r10, rsi               # data pointer
    mov     r11, rdi               # n
    shr     r11, 2                 # n/4

.Lvec_loop:
    vmovdqu ymm0, [r10]            # load 4 data values
    vpxor   ymm1, ymm1, ymm1       # zero for indexing

    # For each of 4 elements, increment corresponding hist bin
    # We'll use a somewhat naive approach: extract each element, use as index
    vpextrd ecx, xmm0, 0
    incq    QWORD PTR [r8+rcx*8]
    vpextrd ecx, xmm0, 1
    incq    QWORD PTR [r8+rcx*8]
    vpextrd ecx, xmm0, 2
    incq    QWORD PTR [r8+rcx*8]
    vpextrd ecx, xmm0, 3
    incq    QWORD PTR [r8+rcx*8]

    vextracti128 xmm0, ymm0, 1
    vpextrd ecx, xmm0, 0
    incq    QWORD PTR [r8+rcx*8]
    vpextrd ecx, xmm0, 1
    incq    QWORD PTR [r8+rcx*8]
    vpextrd ecx, xmm0, 2
    incq    QWORD PTR [r8+rcx*8]
    vpextrd ecx, xmm0, 3
    incq    QWORD PTR [r8+rcx*8]

    add     r10, 32
    dec     r11
    jnz     .Lvec_loop

    # Handle remainder
    mov     r11, rdi
    and     r11, 3
    jz      .Ldone

.Lscalar_remainder:
    mov     rax, [r10]
    incq    QWORD PTR [r8+rax*8]
    add     r10, 8
    dec     r11
    jnz     .Lscalar_remainder
    jmp     .Ldone

.Lscalar:
    xor     ecx, ecx
.Lscalar_loop:
    mov     rax, [rsi+rcx*8]
    incq    QWORD PTR [r8+rax*8]
    inc     rcx
    cmp     rcx, rdi
    jl      .Lscalar_loop

.Ldone:
    ret
.size histogram, .-histogram
