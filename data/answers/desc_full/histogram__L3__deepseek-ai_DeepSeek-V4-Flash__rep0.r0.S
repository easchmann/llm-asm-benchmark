    .text
    .globl histogram
    .type histogram, @function

# void histogram(long n, const long *data, long nbins, long *hist)
# Arguments:
#   rdi = n
#   rsi = data
#   rdx = nbins
#   rcx = hist

histogram:
    push    %rbp
    mov     %rsp, %rbp

    # Ensure nbins is a multiple of 4 for SIMD accumulation
    mov     %rdx, %r8          # r8 = nbins (original)
    mov     %rdx, %r9
    and     $-4, %r9           # r9 = nbins rounded down to multiple of 4
    test    %r9, %r9
    je      .scalar_init       # If less than 4 bins, go scalar

    # Initialize hist[0..nbins-1] to zero in chunks of 4
    mov     %rcx, %rdi         # rdi = hist pointer for init
    xor     %eax, %eax
    mov     %r9, %r10
    shr     $2, %r10           # number of 4-element groups

.Linit_vec:
    xorps   %xmm0, %xmm0
    movups  %xmm0, (%rdi)
    add     $16, %rdi
    dec     %r10
    jnz     .Linit_vec

    # Handle remaining bins (if nbins not multiple of 4)
    mov     %rdx, %r10
    and     $3, %r10
    jz      .init_done
.Linit_scalar:
    movq    $0, (%rdi)
    add     $8, %rdi
    dec     %r10
    jnz     .Linit_scalar
    jmp     .init_done

.scalar_init:
    # All bins scalar init
    mov     %rcx, %rdi
    mov     %rdx, %r10
.Linit_all_scalar:
    movq    $0, (%rdi)
    add     $8, %rdi
    dec     %r10
    jnz     .Linit_all_scalar

.init_done:
    # Now perform counting
    mov     %rdi, %r10         # r10 = hist (original)
    mov     %rsi, %r11         # r11 = data
    mov     %rsi, %r12         # r12 = data for main loop
    xor     %eax, %eax         # loop counter i = 0

    # Check if we can use SIMD (nbins >= 4)
    cmp     $4, %rdx
    jl      .scalar_count

    # SIMD counting: process 4 bins at a time
.Lvector_count:
    cmp     %rax, %rdi         # i < n?
    jge     .done

    mov     (%r12,%rax,8), %r13  # value = data[i]
    mov     %r13, %r14
    and     $-4, %r14            # align to 4-bin group

    # Increment the corresponding 4-bin group
    mov     %r14, %r15
    shr     $2, %r15             # group index
    lea     (%r10,%r15,8), %r15  # pointer to hist+group*4

    movd    %r13, %xmm0
    pcmpeqd %xmm1, %xmm1
    pxor    %xmm2, %xmm2
    movdqa  %xmm2, %xmm3

    # Determine offset within group (0-3)
    mov     %r13, %r14
    and     $3, %r14
    shl     $4, %r14             # offset in bytes = r14 * 8 (but we use 4 lanes)

    # Use a switch-like approach
    test    %r14, %r14
    jz      .inc_group0
    cmp     $8, %r14
    je      .inc_group1
    cmp     $16, %r14
    je      .inc_group2
    jmp     .inc_group3

.inc_group0:
    incq    (%r15)
    jmp     .count_next
.inc_group1:
    incq    8(%r15)
    jmp     .count_next
.inc_group2:
    incq    16(%r15)
    jmp     .count_next
.inc_group3:
    incq    24(%r15)

.count_next:
    inc     %rax
    jmp     .Lvector_count

.scalar_count:
    # Scalar fallback for nbins < 4
    xor     %rax, %rax
.Lscalar_loop:
    cmp     %rax, %rdi
    jge     .done
    mov     (%r12,%rax,8), %r13
    incq    (%r10,%r13,8)
    inc     %rax
    jmp     .Lscalar_loop

.done:
    pop     %rbp
    ret
    .size histogram, .-histogram
