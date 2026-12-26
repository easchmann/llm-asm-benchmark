.globl sort8
.type sort8, @function
sort8:
    shrq $3, %rdi              # rdi = number of groups
    testq %rdi, %rdi
    jz .done

.Lgroups:
    xorl %ecx, %ecx            # i = 0; we'll loop from 1..7
.Louter:
    incl %ecx                  # i++
    cmpl $8, %ecx
    jge .next_group

    movq (%rsi,%rcx,8), %rax   # key = a[i]
    leal -1(%rcx), %edx        # j = i-1

.Linner:
    testl %edx, %edx
    js .Lstore                 # j < 0 -> store key
    movq (%rsi,%rdx,8), %r8
    cmpq %rax, %r8
    jle .Lstore                # if a[j] <= key, done

    # shift right
    movq %r8, 8(%rsi,%rdx,8)
    decl %edx
    jmp .Linner

.Lstore:
    movq %rax, 8(%rsi,%rdx,8)
    jmp .Louter

.next_group:
    addq $64, %rsi
    decq %rdi
    jnz .Lgroups

.done:
    ret
.size sort8, .-sort8
