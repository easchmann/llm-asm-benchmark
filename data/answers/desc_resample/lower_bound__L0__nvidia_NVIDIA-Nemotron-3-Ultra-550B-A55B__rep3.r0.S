.section .text
.globl lower_bound
.type lower_bound, @function

# void lower_bound(long n, const long *sorted, long q, const long *keys, long *idx)
# Computes lower_bound for each key in keys[0..q-1] in sorted[0..n-1].
# System V AMD64 ABI: RDI=n, RSI=sorted, RDX=q, RCX=keys, R8=idx

lower_bound:
    # Save callee-saved registers
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Copy arguments to preserved registers
    movq    %rdi, %r10          # r10 = n
    movq    %rsi, %r11          # r11 = sorted
    movq    %rdx, %r12          # r12 = q
    movq    %rcx, %r13          # r13 = keys
    movq    %r8,  %r14          # r14 = idx
    xorq    %r15, %r15          # r15 = t (loop index)

.loop_keys:
    cmpq    %r15, %r12
    jge     .done               # if t >= q, exit

    # Load key = keys[t]
    movq    (%r13,%r15,8), %rax

    # Binary search: lo = 0, hi = n
    xorq    %rbx, %rbx          # rbx = lo
    movq    %r10, %rcx          # rcx = hi

.search_loop:
    cmpq    %rbx, %rcx
    jge     .search_done        # if lo >= hi, break

    # mid = lo + (hi - lo) / 2
    movq    %rcx, %rdx
    subq    %rbx, %rdx
    shrq    $1, %rdx
    addq    %rbx, %rdx          # rdx = mid

    # Compare sorted[mid] with key
    movq    (%r11,%rdx,8), %rsi # rsi = sorted[mid]
    cmpq    %rax, %rsi
    jl      .less               # if sorted[mid] < key

    # else hi = mid
    movq    %rdx, %rcx
    jmp     .search_loop

.less:
    # lo = mid + 1
    leaq    1(%rdx), %rbx
    jmp     .search_loop

.search_done:
    # Store result: idx[t] = lo
    movq    %rbx, (%r14,%r15,8)

    incq    %r15
    jmp     .loop_keys

.done:
    # Restore callee-saved registers
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

.size lower_bound, .-lower_bound
