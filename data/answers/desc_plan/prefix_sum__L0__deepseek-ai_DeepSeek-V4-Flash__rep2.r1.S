    .text
    .globl prefix_sum

# void prefix_sum(long n, const long *a, long *out)
# rdi = n, rsi = a, rdx = out

prefix_sum:
    # Handle n == 0 (though spec says n >= 1, safe to return)
    test    %rdi, %rdi
    jz      .L_done

    # Compute n_vec = n / 4 and rem = n % 4
    mov     %rdi, %rcx          # rcx = n
    shr     $2, %rcx            # rcx = n_vec = n >> 2
    and     $3, %rdi            # rdi = rem = n & 3

    # Initialize scalar sum to 0
    xor     %eax, %eax

    # Main vector loop: process n_vec groups of 4 elements
    test    %rcx, %rcx
    jz      .L_tail

.L_vector_loop:
    # Load 4 longs from a into ymm0 (32 bytes)
    vmovdqu (%rsi), %ymm0
    
    # Extract each element and accumulate
    # Element 0
    vmovq   %xmm0, %r8          # r8 = a[0]
    add     %r8, %rax           # rax = s + a[0]
    mov     %rax, (%rdx)        # out[0] = rax
    
    # Element 1
    vpermq  $0x39, %ymm0, %ymm1 # move element 1 to position 0
    vmovq   %xmm1, %r8          # r8 = a[1]
    add     %r8, %rax           # rax = s + a[1]
    mov     %rax, 8(%rdx)       # out[1] = rax
    
    # Element 2
    vpermq  $0x4E, %ymm0, %ymm1 # move element 2 to position 0
    vmovq   %xmm1, %r8          # r8 = a[2]
    add     %r8, %rax           # rax = s + a[2]
    mov     %rax, 16(%rdx)      # out[2] = rax
    
    # Element 3
    vpermq  $0x93, %ymm0, %ymm1 # move element 3 to position 0
    vmovq   %xmm1, %r8          # r8 = a[3]
    add     %r8, %rax           # rax = s + a[3]
    mov     %rax, 24(%rdx)      # out[3] = rax

    # Advance pointers by 32 bytes
    add     $32, %rsi
    add     $32, %rdx

    # Decrement n_vec, loop if not zero
    dec     %rcx
    jnz     .L_vector_loop

.L_tail:
    # rdi = rem (0..3), rax = current sum
    test    %rdi, %rdi
    jz      .L_done

.L_tail_loop:
    mov     (%rsi), %r8
    add     %r8, %rax
    mov     %rax, (%rdx)
    add     $8, %rsi
    add     $8, %rdx
    dec     %rdi
    jnz     .L_tail_loop

.L_done:
    vzeroupper
    ret
