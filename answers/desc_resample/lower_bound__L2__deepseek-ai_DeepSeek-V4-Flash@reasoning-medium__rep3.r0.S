.text
.globl lower_bound
# void lower_bound(long n, const long *sorted, long q, const long *keys, long *idx)
# rdi = n, rsi = sorted, rdx = q, rcx = keys, r8 = idx
lower_bound:
    pushq %rbx              # preserve rbx

    xorl %r9d, %r9d         # i = 0
.Lloop:
    cmpq %r9, %rdx          # if (i >= q) done
    jle .Ldone

    movq (%rcx,%r9,8), %rax # key = keys[i]

    xorl %r10d, %r10d       # low = 0
    movq %rdi, %r11         # high = n

.Lwhile:
    cmpq %r10, %r11         # while (low < high)
    jle .Lendwhile

    movq %r11, %rbx
    subq %r10, %rbx
    shrq $1, %rbx
    addq %r10, %rbx         # mid = low + (high-low)/2

    cmpq %rax, (%rsi,%rbx,8)# signed compare sorted[mid] vs key
    jl .Lset_low

    movq %rbx, %r11         # high = mid
    jmp .Lendif

.Lset_low:
    leaq 1(%rbx), %r10      # low = mid + 1

.Lendif:
    jmp .Lwhile

.Lendwhile:
    movq %r10, (%r8,%r9,8)  # idx[i] = low
    incq %r9
    jmp .Lloop

.Ldone:
    popq %rbx
    ret
