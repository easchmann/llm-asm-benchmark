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

    # Process scalar remainder first if n < 32
    cmp     $32, %rdi
    jl      .Lscalar_hist

    # Process 4 elements at a time with AVX2, but handle remainder first
    mov     %rbx, %r15
    and     $3, %r15            # remainder count
    test    %r15, %r15
    je      .Lno_rem_hist

    # Process remainder elements
    lea     (%r13,%r15,8), %rbp  # data + rem*8 (start of vector part)
    mov     %rbx, %r14
    sub     %r15, %r14          # vector part length
    mov     %r15, %r15          # rem count
    xor     %r9, %r9
.Lrem_hist:
    cmp     %r9, %r15
    jbe     .Lvec_hist_start
    mov     (%r13,%r9,8), %rax
    incq    (%r12,%rax,8)
    inc     %r9
    jmp     .Lrem_hist

.Lno_rem_hist:
    mov     %rbx, %r14          # vector part length = n
    mov     %r13, %rbp          # data pointer

.Lvec_hist_start:
    # Process r14 elements (multiple of 4) starting from rbp
    mov     %r14, %r15
    shr     $2, %r15            # number of 4-element chunks
    xor     %r9, %r9            # chunk index
.Lvec_hist_loop:
    mov     %r9, %rax
    shl     $2, %rax            # element offset = chunk*4
    vmovdqu (%rbp,%rax,8), %xmm0
    vpextrq $0, %xmm0, %rcx
    incq    (%r12,%rcx,8)
    vpextrq $1, %xmm0, %rcx
    incq    (%r12,%rcx,8)
    vpextrq $2, %xmm0, %rcx
    incq    (%r12,%rcx,8)
    vpextrq $3, %xmm0, %rcx
    incq    (%r12,%rcx,8)
    inc     %r9
    cmp     %r15, %r9
    jb      .Lvec_hist_loop
    jmp     .Ldone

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
