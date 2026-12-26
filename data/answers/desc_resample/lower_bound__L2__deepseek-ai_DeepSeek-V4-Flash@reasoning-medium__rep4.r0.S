.text
.globl lower_bound
.type lower_bound, @function

# void lower_bound(long n, const long *sorted, long q, const long *keys, long *idx)
# System V AMD64: rdi = n, rsi = sorted, rdx = q, rcx = keys, r8 = idx
lower_bound:
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    movq %rdi, %r12          # r12 = n
    movq %rdx, %r13          # r13 = q
    movq %rcx, %r14          # r14 = keys
    movq %r8,  %r15          # r15 = idx

    testq %r13, %r13
    jz   .Lreturn            # q == 0? (not needed but safe)

    xorl %ebx, %ebx          # t = 0
.Louter:
    movq (%r14,%rbx,8), %r9  # key = keys[t]

    xorl %eax, %eax          # low = 0
    movq %r12, %r11          # high = n

.Lbinloop:
    cmpq %r11, %rax          # low >= high ?
    jae  .Lfound             # yes → answer = low

    movq %r11, %rdx
    subq %rax, %rdx          # high - low
    shrq %rdx                # (high - low) / 2
    addq %rax, %rdx          # mid = low + (high - low) / 2

    cmpq %r9, (%rsi,%rdx,8)  # compare sorted[mid] with key
    jl   .Lsetlow            # if sorted[mid] < key → low = mid+1
    movq %rdx, %r11          # else high = mid
    jmp  .Lbinloop

.Lsetlow:
    leaq 1(%rdx), %rax       # low = mid + 1
    jmp  .Lbinloop

.Lfound:
    movq %rax, (%r15,%rbx,8) # idx[t] = low
    incq %rbx
    cmpq %r13, %rbx          # t < q ?
    jl   .Louter

.Lreturn:
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    ret
.size lower_bound, .-lower_bound

.section .note.GNU-stack,"",@progbits
