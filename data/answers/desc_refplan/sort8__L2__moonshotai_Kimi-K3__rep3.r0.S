    .text
    .globl  sort8
    .type   sort8, @function

# void sort8(long n, long *a)
#   rdi = n   (positive multiple of 8)
#   rsi = a   (array of n signed 64-bit elements, sorted in place)
#
# Sorts each consecutive block of 8 longs into non-decreasing order
# using insertion sort.  Uses only caller-saved registers
# (rax, rcx, rdx, rsi, rdi, r8); nothing is saved or restored.

sort8:
    shr     $3, %rdi                # rdi = number of groups (n / 8)
    test    %rdi, %rdi
    je      .Ldone                  # (defensive; n > 0 per contract)

.Lgroup:                            # --- process one group of 8 ---
    mov     $1, %rcx                # i = 1

.Louter:                            # for (i = 1; i < 8; i++)
    mov     (%rsi,%rcx,8), %rax     #   key = a[i]
    lea     -1(%rcx), %rdx          #   j = i - 1

.Linner:                            #   while (j >= 0 && a[j] > key)
    test    %rdx, %rdx
    js      .Linsert                #     j < 0 -> stop
    mov     (%rsi,%rdx,8), %r8      #     r8 = a[j]
    cmp     %rax, %r8               #     compare a[j] vs key (signed)
    jle     .Linsert                #     a[j] <= key -> stop
    mov     %r8, 8(%rsi,%rdx,8)     #     a[j+1] = a[j]
    dec     %rdx                    #     j--
    jmp     .Linner

.Linsert:
    mov     %rax, 8(%rsi,%rdx,8)    #   a[j+1] = key
    inc     %rcx                    #   i++
    cmp     $8, %rcx
    jl      .Louter

    add     $64, %rsi               # advance to next group (8 * 8 bytes)
    dec     %rdi
    jnz     .Lgroup

.Ldone:
    ret
    .size   sort8, .-sort8

    .section .note.GNU-stack,"",@progbits
