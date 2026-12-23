    .text
    .globl histogram
    .type histogram, @function

histogram:
    # Arguments:
    #   rdi = n
    #   rsi = data
    #   rdx = nbins
    #   rcx = hist

    push    %rbx
    push    %rbp
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    # Zero out hist array (length = nbins)
    mov     %rdx, %rbx          # rbx = nbins
    mov     %rcx, %r12          # r12 = hist

    # Check if nbins is large enough for vectorized clear
    cmp     $32, %rdx
    jl      .Lscalar_zero

    # AVX2 zero on groups of 4 longs (32 bytes)
    vpxor   %ymm0, %ymm0, %ymm0
    mov     %rdx, %r13
    shr     $2, %r13            # number of 4-long chunks
    xor     %r14, %r14          # chunk index
.Lzero_vec:
    # Compute offset = r14 * 32
    mov     %r14, %rax
    shl     $5, %rax
    vmovdqu %ymm0, (%r12,%rax)
    inc     %r14
    cmp     %r13, %r14
    jb      .Lzero_vec

    # Remaining elements (nbins % 4)
    mov     %rdx, %r15
    and     $3, %r15            # remainder count
    # Compute pointer to after last chunk
    mov     %r14, %rax
    shl     $5, %rax
    lea     (%r12,%rax), %rbp   # pointer to after last chunk
    xor     %r13, %r13
.Lzero_rem:
    cmp     %r13, %r15
    jbe     .Lhist_done
    movq    $0, (%rbp,%r13,8)
    inc     %r13
    jmp     .Lzero_rem

.Lscalar_zero:
    xor     %r13, %r13
.Lzero_scalar_loop:
    cmp     %r13, %rbx
    jbe     .Lhist_done
    movq    $0, (%r12,%r13,8)
    inc     %r13
    jmp     .Lzero_scalar_loop

.Lhist_done:
    # Now do histogram
    test    %rdi, %rdi
    je      .Ldone
    mov     %rdi, %rbx          # rbx = n
    mov     %rsi, %r13          # r13 = data
    mov     %rcx, %r12          # r12 = hist

    # Check if we can use AVX2 for speed
    cmp     $32, %rdx
    jl      .Lscalar_hist

    # Process 4 elements at a time with AVX2
    xor     %r14, %r14          # i = 0 (in elements)
    mov     %rbx, %r15
    shr     $2, %r15            # number of 4-element chunks
    test    %r15, %r15
    je      .Lscalar_hist_rem

.Lvec_hist_loop:
    vmovdqu (%r13,%r14,8), %xmm0
    # Extract 64-bit values and increment
    vpextrq $0, %xmm0, %rax
    incq    (%r12,%rax,8)
    vpextrq $1, %xmm0, %rax
    incq    (%r12,%rax,8)
    vpextrq $2, %xmm0, %rax
    incq    (%r12,%rax,8)
    vpextrq $3, %xmm0, %rax
    incq    (%r12,%rax,8)
    add     $4, %r14
    cmp     %r15, %r14
    jb      .Lvec_hist_loop

.Lscalar_hist_rem:
    # Remainder elements after 4-element chunks
    mov     %rbx, %rax
    shr     $2, %rax            # number of chunks
    shl     $2, %rax            # elements processed
    cmp     %rax, %rbx
    je      .Ldone
    lea     (%r13,%rax,8), %rbp  # data + processed*8
    sub     %rax, %rbx          # remaining elements
    xor     %r15, %r15
.Lrem_loop:
    cmp     %r15, %rbx
    jbe     .Ldone
    mov     (%rbp,%r15,8), %rax
    incq    (%r12,%rax,8)
    inc     %r15
    jmp     .Lrem_loop

.Lscalar_hist:
    xor     %r14, %r14          # i = 0
.Lscalar_hist_loop:
    cmp     %r14, %rbx
    jbe     .Ldone
    mov     (%r13,%r14,8), %rax
    incq    (%r12,%rax,8)
    inc     %r14
    jmp     .Lscalar_hist_loop

.Ldone:
    vzeroupper
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbp
    pop     %rbx
    ret
    .size histogram, .-histogram
