.section .text
.globl sort8
.type sort8, @function
# void sort8(long n, long *a)
# Sort each consecutive group of 8 signed 64-bit integers in place using insertion sort.
# n (in %rdi) is a positive multiple of 8.
# a (in %rsi) points to the array.
sort8:
    shr     $3, %rdi            # convert element count to group count (n/8)
    test    %rdi, %rdi
    jz      .Lend               # no groups (should not happen per spec)

.Lgroup_loop:
    # Process one group of 8 elements at %rsi
    mov     $1, %rcx            # i = 1
.Li_loop:
    mov     (%rsi, %rcx, 8), %rax   # key = a[i]
    lea     -1(%rcx), %rdx          # j = i - 1
.Lj_loop:
    test    %rdx, %rdx
    js      .Linsert                # if j < 0, exit inner loop
    mov     (%rsi, %rdx, 8), %r8    # tmp = a[j]
    cmp     %rax, %r8               # compare tmp > key (signed)
    jle     .Linsert                # if tmp <= key, exit inner loop
    mov     %r8, 8(%rsi, %rdx, 8)   # a[j+1] = a[j]
    dec     %rdx                    # j--
    jmp     .Lj_loop
.Linsert:
    mov     %rax, 8(%rsi, %rdx, 8)  # a[j+1] = key
    inc     %rcx                    # i++
    cmp     $8, %rcx
    jne     .Li_loop                # continue while i < 8

    add     $64, %rsi               # advance to next group (8 * 8 bytes)
    dec     %rdi
    jnz     .Lgroup_loop

.Lend:
    ret
.size sort8, .-sort8
