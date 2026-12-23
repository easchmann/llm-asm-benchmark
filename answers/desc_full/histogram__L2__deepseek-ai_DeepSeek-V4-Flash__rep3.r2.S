    .text
    .globl histogram
    .type histogram, @function

# void histogram(long n, const long *data, long nbins, long *hist)
# rdi = n, rsi = data, rdx = nbins, rcx = hist

histogram:
    # Save callee-saved registers
    push    %rbx
    push    %r12
    push    %r13
    push    %r14

    # Move arguments to callee-saved registers
    mov     %rdi, %r12          # n
    mov     %rsi, %r13          # data
    mov     %rdx, %r14          # nbins
    mov     %rcx, %rbx          # hist

    # Clear hist array
    xor     %eax, %eax
    mov     %r14, %r8           # nbins
    shl     $3, %r8             # nbins * 8 bytes
    xor     %edx, %edx
.Lzero_loop:
    mov     %rax, (%rbx,%rdx)
    add     $8, %rdx
    cmp     %r8, %rdx
    jl      .Lzero_loop

    # If n <= 0, return
    test    %r12, %r12
    jle     .Ldone

    # Handle small n with scalar loop
    cmp     $16, %r12
    jb      .Lscalar

    # Vectorized main loop using AVX2
    # Process 4 long values per iteration (32 bytes)
    mov     %r13, %r10          # data pointer
    mov     %r12, %r11          # n
    shr     $2, %r11            # n/4

.Lvec_loop:
    vmovdqu (%r10), %ymm0       # load 4 data values

    # Process each of the 4 elements in the YMM register
    # Extract and increment each bin
    vmovq   %xmm0, %rcx         # low 64 bits of xmm0
    incq    (%rbx,%rcx,8)
    vpextrq $1, %xmm0, %rcx     # high 64 bits of xmm0
    incq    (%rbx,%rcx,8)

    vextracti128 $1, %ymm0, %xmm1
    vmovq   %xmm1, %rcx         # low 64 bits of xmm1
    incq    (%rbx,%rcx,8)
    vpextrq $1, %xmm1, %rcx     # high 64 bits of xmm1
    incq    (%rbx,%rcx,8)

    add     $32, %r10
    dec     %r11
    jnz     .Lvec_loop

    # Handle remainder
    mov     %r12, %r11
    and     $3, %r11
    jz      .Ldone

.Lscalar_remainder:
    mov     (%r10), %rax
    incq    (%rbx,%rax,8)
    add     $8, %r10
    dec     %r11
    jnz     .Lscalar_remainder
    jmp     .Ldone

.Lscalar:
    xor     %ecx, %ecx
.Lscalar_loop:
    mov     (%r13,%rcx,8), %rax
    incq    (%rbx,%rax,8)
    inc     %rcx
    cmp     %r12, %rcx
    jl      .Lscalar_loop

.Ldone:
    # Restore callee-saved registers
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    ret

.size histogram, .-histogram
