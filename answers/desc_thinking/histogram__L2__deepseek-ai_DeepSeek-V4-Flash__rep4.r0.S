.section .text
.globl histogram

# void histogram(long n, const long *data, long nbins, long *hist)
# rdi = n, rsi = data, rdx = nbins, rcx = hist

histogram:
    # Prologue
    push %rbp
    mov %rsp, %rbp

    # Clear the histogram buffer (nbins entries) to zero
    xor %eax, %eax
    mov %rdx, %r9                     # r9 = nbins
    mov %rcx, %r8                     # r8 = hist base
    test %r9, %r9
    jz .L_done
    # Use SSE to zero 2 longs at a time if possible
    xorps %xmm0, %xmm0
    mov %r9, %rcx
    shr $1, %rcx                      # number of pairs
    and $1, %r9d                      # remainder
    je .L_clear_pairs
    movq %xmm0, (%r8)                 # clear one long
    lea 8(%r8), %r8
.L_clear_pairs:
    test %rcx, %rcx
    jz .L_clear_done
.L_clear_loop:
    movups %xmm0, (%r8)
    add $16, %r8
    dec %rcx
    jnz .L_clear_loop
.L_clear_done:

    # Now process data
    mov %rdi, %rax                    # number of elements n
    test %rax, %rax
    jz .L_done
    mov %rsi, %rdx                    # data pointer
    mov %r8, %rcx                     # hist pointer (after clearing, but we'll use original base)
    mov %r9, %r10                     # keep nbins in r10
    mov %rdx, %rsi                    # data
    # We'll use rcx as hist base, rsi as data ptr, rdi = n, rdx = nbins

    # Restore original values since we clobbered them:
    mov %rdi, %rax                    # n
    mov %rsi, %rdx                    # data
    mov %r10, %r9                     # nbins
    mov %rcx, %r8                     # hist base

    # Main loop over data
    lea (%rdx,%rax,8), %r11           # end pointer
    jmp .L_test

.L_loop:
    mov (%rdx), %rax                  # load data_i
    # increment hist[data_i] (use 64-bit indexing)
    lea (%r8,%rax,8), %r10
    incq (%r10)
    add $8, %rdx
.L_test:
    cmp %r11, %rdx
    jne .L_loop

.L_done:
    # Epilogue
    pop %rbp
    ret
