# sort8(long n, long *a)
# Sorts each consecutive group of 8 longs (signed 64-bit) into ascending order, in place.
# AT&T syntax, System V AMD64 calling convention, GNU assembler.

    .text
    .globl sort8
    .type  sort8, @function
sort8:
    # rdi = n, rsi = a
    sar  $3, %rdi              # number of groups = n / 8 (exact for positive multiple of 8)
    test %rdi, %rdi
    je   .Ldone                # no groups (defensive; n > 0 promised)

.Lgroup_loop:
    # ---- insertion sort of the 8 longs at (%rsi) ----
    # rcx = i   (index of key, 1..7)
    # rax = key
    # rdx = j   (inner index scanning backwards)
    # r8  = element being compared/moved
    mov  $1, %rcx              # i = 1
.Lfor_i:
    mov  (%rsi,%rcx,8), %rax   # key = a[i]
    lea  -1(%rcx), %rdx        # j = i - 1
.Lwhile:
    test %rdx, %rdx
    js   .Lplace               # j < 0 -> place key at slot j+1 (= 0)
    mov  (%rsi,%rdx,8), %r8    # r8 = a[j]
    cmp  %rax, %r8
    jle  .Lplace               # a[j] <= key (signed) -> done shifting
    mov  %r8, 8(%rsi,%rdx,8)   # a[j+1] = a[j]
    dec  %rdx
    jmp  .Lwhile
.Lplace:
    mov  %rax, 8(%rsi,%rdx,8)  # a[j+1] = key   (works with j = -1 too)
    inc  %rcx
    cmp  $7, %rcx
    jbe  .Lfor_i               # i = 1..7

    add  $64, %rsi             # next group of 8 longs (8 * 8 bytes)
    dec  %rdi
    jne  .Lgroup_loop

.Ldone:
    ret
    .size sort8, .-sort8
