.section .text
.globl histogram
.type histogram, @function
histogram:
    # rdi = n (long)
    # rsi = data (const long*)
    # rdx = nbins (long)
    # rcx = hist (long*)

    # Zero the histogram array using 256-bit stores (4 longs at a time)
    vxorps   %ymm0, %ymm0, %ymm0          # ymm0 = 0
    mov      %rcx, %r9                    # r9 = running pointer for zeroing
    mov      %rdx, %r10                   # r10 = nbins
    shr      $2, %r10                     # r10 = nbins / 4
    test     %r10, %r10
    jz       .zero_remainder
.zero_loop:
    vmovdqu  %ymm0, (%r9)                 # store 4 zero counts
    add      $32, %r9                     # advance by 4*8 bytes
    dec      %r10
    jnz      .zero_loop
.zero_remainder:
    and      $3, %rdx                     # rdx = nbins % 4
    jz       .zero_done
    xor      %rax, %rax
.rem_loop:
    mov      %rax, (%r9)                  # scalar zero store
    add      $8, %r9
    dec      %rdx
    jnz      .rem_loop
.zero_done:
    # rcx still holds the base address of hist

    # Count occurrences: loop over data array
    test     %rdi, %rdi
    jz       .done
    mov      %rdi, %r9                    # r9 = n
    shr      $2, %r9                      # r9 = n / 4
    jz       .scalar_loop
.vector_loop:
    mov      (%rsi), %rax                 # load 4 values sequentially
    incq     (%rcx, %rax, 8)
    mov      8(%rsi), %rax
    incq     (%rcx, %rax, 8)
    mov      16(%rsi), %rax
    incq     (%rcx, %rax, 8)
    mov      24(%rsi), %rax
    incq     (%rcx, %rax, 8)
    add      $32, %rsi                    # advance data pointer by 4 elements
    dec      %r9
    jnz      .vector_loop
.scalar_loop:
    and      $3, %rdi                     # rdi = n % 4
    jz       .done
.scalar_loop_body:
    mov      (%rsi), %rax
    incq     (%rcx, %rax, 8)
    add      $8, %rsi
    dec      %rdi
    jnz      .scalar_loop_body
.done:
    vzeroupper                            # clean upper YMM state for caller
    ret
.size histogram, .-histogram
