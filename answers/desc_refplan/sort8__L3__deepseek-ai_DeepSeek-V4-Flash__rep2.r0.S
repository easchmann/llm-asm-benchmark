    .text
    .globl sort8
sort8:
    # rdi = n, rsi = a
    shrq    $3, %rdi            # rdi = n / 8 (number of groups)
    testq   %rdi, %rdi
    jz      .Ldone              # if no groups, return

.Louter:
    # rsi points to current group of 8 longs
    movq    $1, %rcx            # i = 1
.Lloop_i:
    cmpq    $8, %rcx
    jge     .Lnext_group         # if i >= 8, move to next group

    movq    (%rsi,%rcx,8), %rax  # key = a[i]
    leaq    -1(%rcx), %rdx       # j = i - 1

.Lwhile:
    cmpq    $0, %rdx
    jl      .Linsert             # if j < 0, insert key at j+1
    movq    (%rsi,%rdx,8), %r8
    cmpq    %rax, %r8
    jle     .Linsert             # if a[j] <= key, done shifting

    # shift a[j] to a[j+1]
    movq    %r8, 8(%rsi,%rdx,8)
    decq    %rdx                 # j--
    jmp     .Lwhile

.Linsert:
    # a[j+1] = key
    movq    %rax, 8(%rsi,%rdx,8)

    incq    %rcx                 # i++
    jmp     .Lloop_i

.Lnext_group:
    addq    $64, %rsi            # advance to next group
    decq    %rdi
    jnz     .Louter

.Ldone:
    ret
