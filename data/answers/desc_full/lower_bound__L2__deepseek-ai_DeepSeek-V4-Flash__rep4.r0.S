.text
.globl lower_bound
.type lower_bound, @function

# void lower_bound(long n, const long *sorted, long q, const long *keys, long *idx)
# rdi = n, rsi = sorted, rdx = q, rcx = keys, r8 = idx
lower_bound:
    pushq %rbp
    movq %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # Save arguments
    movq %rdi, %r12          # n
    movq %rsi, %r13          # sorted
    movq %rdx, %r14          # q
    movq %rcx, %r15          # keys
    movq %r8, %r9            # idx

    # Loop over q keys
    xorq %r8, %r8            # t = 0
.Louter_loop:
    cmpq %r14, %r8           # t < q?
    jge .Ldone

    # Binary search for current key
    movq (%r15,%r8,8), %r10  # key = keys[t]
    xorq %rax, %rax          # lo = 0
    movq %r12, %rdx          # hi = n

.Lbinary_loop:
    cmpq %rdx, %rax          # lo >= hi?
    jge .Lfound

    movq %rax, %r11
    addq %rdx, %r11
    shrq %r11               # mid = (lo + hi) / 2

    movq (%r13,%r11,8), %rcx # sorted[mid]
    cmpq %r10, %rcx          # sorted[mid] < key?
    jge .Lgo_left

    movq %r11, %rax
    incq %rax                # lo = mid + 1
    jmp .Lbinary_loop

.Lgo_left:
    movq %r11, %rdx          # hi = mid
    jmp .Lbinary_loop

.Lfound:
    movq %rax, (%r9,%r8,8)   # idx[t] = lo
    incq %r8
    jmp .Louter_loop

.Ldone:
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret
.size lower_bound, .-lower_bound
