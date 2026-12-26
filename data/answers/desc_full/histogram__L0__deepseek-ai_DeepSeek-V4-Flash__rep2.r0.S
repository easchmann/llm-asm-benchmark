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
    xor     %eax, %eax
    mov     %rdx, %rbx          # rbx = nbins (preserve)
    test    %rdx, %rdx
    je      .Lhist_done
    mov     %rcx, %r12          # r12 = hist

    # Check if nbins is large enough for vectorized clear
    cmp     $32, %rdx
    jl      .Lscalar_zero

    # AVX2 zero on groups of 4 longs (32 bytes)
    vpxor   %ymm0, %ymm0, %ymm0
    mov     %rdx, %r13
    shr     $2, %r13            # number of 4-long chunks
    xor     %r14, %r14
.Lzero_vec:
    vmovdqu %ymm0, (%r12,%r14,8)
    add     $4, %r14
    cmp     %r13, %r14
    jb      .Lzero_vec

    # Remaining elements (nbins % 4)
    mov     %rdx, %r15
    and     $3, %r15
    mov     %r15, %rbp
    xor     %r15, %r15
.Lzero_rem:
    test    %rbp, %rbp
    je      .Lhist_done
    movq    $0, (%r12,%r14,8)
    inc     %r14
    dec     %rbp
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

    # Check if we can use AVX2 gather for speed
    cmp     $32, %rdx
    jl      .Lscalar_hist

    # Gather 8 values at a time (AVX2)
    xor     %r14, %r14          # i = 0
    mov     %rbx, %r15
    shr     $3, %r15            # number of 8-element chunks
    test    %r15, %r15
    je      .Lscalar_hist_rem

.Lvec_hist_loop:
    vmovdqu (%r13,%r14,8), %ymm0
    vextracti128 $1, %ymm0, %xmm1
    vmovd   %xmm0, %eax
    incq    (%r12,%rax,8)
    vpextrd $1, %xmm0, %eax
    incq    (%r12,%rax,8)
    vpextrd $2, %xmm0, %eax
    incq    (%r12,%rax,8)
    vpextrd $3, %xmm0, %eax
    incq    (%r12,%rax,8)
    vmovd   %xmm1, %eax
    incq    (%r12,%rax,8)
    vpextrd $1, %xmm1, %eax
    incq    (%r12,%rax,8)
    vpextrd $2, %xmm1, %eax
    incq    (%r12,%rax,8)
    vpextrd $3, %xmm1, %eax
    incq    (%r12,%rax,8)
    add     $8, %r14
    cmp     %r15, %r14
    jb      .Lvec_hist_loop

.Lscalar_hist_rem:
    shl     $3, %r14            # i*8
    mov     %rbx, %rax
    sub     %r15, %rax
    shl     $3, %r15
    sub     %r15, %rax         # remaining elements = n - (chunks*8)
    lea     (%r13,%r14), %rbp   # data + i
    xor     %r15, %r15
.Lrem_loop:
    cmp     %r15, %rax
    jbe     .Ldone
    mov     (%rbp,%r15,8), %ecx
    incq    (%r12,%rcx,8)
    inc     %r15
    jmp     .Lrem_loop

.Lscalar_hist:
    xor     %r14, %r14          # i = 0
.Lscalar_hist_loop:
    cmp     %r14, %rbx
    jbe     .Ldone
    mov     (%r13,%r14,8), %eax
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
