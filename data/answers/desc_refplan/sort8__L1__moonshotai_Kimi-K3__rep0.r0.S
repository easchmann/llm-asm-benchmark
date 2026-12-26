/* sort8: sort each group of 8 consecutive longs ascending, in place.
   void sort8(long n, long *a)
   n in rdi (positive multiple of 8), a in rsi.
   Scalar insertion sort per group; signed 64-bit comparisons.
   Uses only caller-saved registers; no stack, no calls, no vectors. */

    .text
    .globl  sort8
    .type   sort8, @function
sort8:
    shrq    $3, %rdi                # rdi = number of groups (n / 8)

.Lgroup_loop:
    testq   %rdi, %rdi
    jz      .Ldone                  # no groups left -> return

    movq    $1, %rcx                # i = 1 (outer index)
.Louter_loop:
    cmpq    $8, %rcx
    jge     .Lnext_group            # i == 8 -> group finished

    movq    (%rsi,%rcx,8), %rax     # key = a[i]
    leaq    -1(%rcx), %rdx          # j = i - 1

.Linner_loop:
    testq   %rdx, %rdx
    js      .Linsert                # j < 0 -> insert key at a[0]
    movq    (%rsi,%rdx,8), %r8      # r8 = a[j]
    cmpq    %rax, %r8
    jle     .Linsert                # a[j] <= key -> insert after a[j]
    movq    %r8, 8(%rsi,%rdx,8)     # a[j+1] = a[j]   (signed a[j] > key)
    decq    %rdx                    # --j
    jmp     .Linner_loop

.Linsert:
    movq    %rax, 8(%rsi,%rdx,8)    # a[j+1] = key
    incq    %rcx                    # ++i
    jmp     .Louter_loop

.Lnext_group:
    addq    $64, %rsi               # advance to next group of 8
    decq    %rdi
    jmp     .Lgroup_loop

.Ldone:
    ret
    .size   sort8, . - sort8
