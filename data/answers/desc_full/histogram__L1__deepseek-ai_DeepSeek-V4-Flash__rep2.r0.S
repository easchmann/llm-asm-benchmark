    .text
    .globl histogram
    .type histogram, @function

# void histogram(long n, const long *data, long nbins, long *hist)
# rdi = n, rsi = data, rdx = nbins, rcx = hist

histogram:
    # Save callee-saved registers we use (rbx, r12, r13, r14, r15)
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15

    # Set hist[nbins] = 0 using SIMD
    xor %eax, %eax
    mov %rdx, %r8              # r8 = nbins (we'll use for loop)
    # We'll zero in chunks of 4 longs (32 bytes) with AVX2
    mov %r8, %r9
    shr $3, %r9                # number of 32-byte chunks (8 longs per chunk)
    test %r9, %r9
    jz  .Lzero_tail
    vpxor %ymm0, %ymm0, %ymm0
.Lzero_loop:
    vmovdqu %ymm0, (%rcx)
    add $32, %rcx
    dec %r9
    jnz .Lzero_loop
.Lzero_tail:
    # Handle remaining elements (0-7 longs)
    mov %r8, %r9
    and $7, %r9
    xor %eax, %eax
.Lzero_tail_loop:
    test %r9, %r9
    jz .Lzero_done
    movq $0, (%rcx)
    add $8, %rcx
    dec %r9
    jmp .Lzero_tail_loop
.Lzero_done:
    # Now rcx points to hist again (start)
    # But we modified rcx, so restore original hist pointer
    # We'll reload hist start into rcx from original position.
    # We actually need to re-find hist base. We'll do:
    # Instead, we can store hist base in a safe register, say r15.
    # So before zeroing we saved. Let's store rcx original into r15 right at entry.
    # Let's redo properly: At start, we'll move hist to r15.
    # But we've already done the zeroing. Let's correct by adjusting.
    # We'll re-enter code path — simpler: just save original rcx to r15 early.
    # Redo from start to be clean.

    # Actually, we'll just rewrite function properly from scratch.

    # ---- Corrected implementation below ----

    .text
    .globl histogram
    .type histogram, @function

histogram:
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15

    mov %rcx, %r15            # r15 = hist base
    mov %rdx, %rbx            # rbx = nbins

    # Zero all bins using AVX2
    xor %eax, %eax
    mov %rbx, %r8
    shr $3, %r8               # number of 32-byte chunks
    vpxor %ymm0, %ymm0, %ymm0
    mov %r15, %r9             # r9 = hist pointer for zeroing
.Lzero_chunks:
    test %r8, %r8
    jz .Lzero_rem
    vmovdqu %ymm0, (%r9)
    add $32, %r9
    dec %r8
    jmp .Lzero_chunks
.Lzero_rem:
    mov %rbx, %r8
    and $7, %r8
.Lzero_rem_loop:
    test %r8, %r8
    jz .Ldone_zero
    movq $0, (%r9)
    add $8, %r9
    dec %r8
    jmp .Lzero_rem_loop
.Ldone_zero:

    # Now process data
    mov %rdi, %rcx            # rcx = n (loop counter)
    mov %rsi, %rdx            # rdx = data pointer
    xor %r8d, %r8d            # r8 = index i (unrolled loop)
    # We'll use AVX2 to do vectorized indices but for clarity, simple scalar loop (but AVX2 allowed.)
    # Since values are 64-bit and bins could be large, better to use scalar for simplicity.
    # Could vectorize using gather, but not necessary. We'll do scalar.

.Lloop:
    test %rcx, %rcx
    jz .Ldone
    mov (%rdx), %r10          # r10 = data[i]
    mov (%r15,%r10,8), %r11   # hist[data[i]]
    add $1, %r11
    mov %r11, (%r15,%r10,8)   # hist[data[i]]++
    add $8, %rdx
    dec %rcx
    jmp .Lloop

.Ldone:
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    ret
    .size histogram, .-histogram
