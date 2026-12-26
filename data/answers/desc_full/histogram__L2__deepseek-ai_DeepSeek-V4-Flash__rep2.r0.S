/* histogram - count occurrences of each value in data */
.globl histogram

.text
histogram:
    # System V: rdi = n, rsi = data, rdx = nbins, rcx = hist
    # We'll use r8 for loop counters, etc.

    # Check if n == 0 (shouldn't happen per spec, but safe)
    test %rdi, %rdi
    jz   .Ldone

    # Zero out hist array
    xor  %eax, %eax
    mov  %rdx, %r9          # r9 = nbins
.Lzero_loop:
    mov  %rax, (%rcx, %r9, 8)   # hist[r9-1] = 0 (shift index)
    dec  %r9
    jnz  .Lzero_loop

    # Main histogram loop
    # rdi = n, rsi = data, rdx = nbins, rcx = hist
    xor  %r8, %r8           # i = 0
.Lloop:
    cmp  %rdi, %r8
    jae  .Ldone

    mov  (%rsi, %r8, 8), %rax   # data[i]
    # Check bounds (assuming valid per spec, but safe)
    cmp  %rdx, %rax
    jae  .Lskip_inc

    incq (%rcx, %rax, 8)    # hist[data[i]]++

.Lskip_inc:
    inc  %r8
    jmp  .Lloop

.Ldone:
    ret
