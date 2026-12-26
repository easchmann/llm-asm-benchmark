#include <linux/unistd.h>

.text
.globl lower_bound
.type lower_bound, @function

lower_bound:
    # Function prologue
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Register assignment:
    # rdi = n
    # rsi = sorted (const long *)
    # rdx = q
    # rcx = keys (const long *)
    # r8  = idx (long *)

    # Save arguments to callee-saved registers
    movq    %rdi, %r12        # r12 = n
    movq    %rsi, %r13        # r13 = sorted
    movq    %rdx, %r14        # r14 = q
    movq    %rcx, %r15        # r15 = keys
    # r8 = idx (already in register)

    # Check if q <= 0 (though problem states q >= 1)
    testq   %r14, %r14
    jle     .Ldone

    # Initialize loop counter t = 0
    xorq    %rax, %rax        # rax = t = 0

.Louter_loop:
    # Load keys[t]
    movq    (%r15,%rax,8), %rbx   # rbx = keys[t]

    # Binary search initialization
    xorq    %rdx, %rdx        # rdx = lo = 0
    movq    %r12, %rcx        # rcx = hi = n

.Lbinary_search:
    cmpq    %rdx, %rcx        # compare lo and hi
    jge     .Lsearch_done     # if lo >= hi, exit loop

    # mid = lo + (hi - lo) / 2
    movq    %rcx, %rsi
    subq    %rdx, %rsi        # rsi = hi - lo
    shrq    $1, %rsi          # rsi = (hi - lo) / 2
    addq    %rdx, %rsi        # rsi = mid

    # Load sorted[mid]
    movq    (%r13,%rsi,8), %rdi   # rdi = sorted[mid]

    # Compare sorted[mid] < keys[t]
    cmpq    %rbx, %rdi
    jge     .Lelse_branch     # if sorted[mid] >= keys[t], go to else

    # if branch: lo = mid + 1
    leaq    1(%rsi), %rdx     # rdx = mid + 1
    jmp     .Lbinary_search

.Lelse_branch:
    # else branch: hi = mid
    movq    %rsi, %rcx        # rcx = mid
    jmp     .Lbinary_search

.Lsearch_done:
    # Store result: idx[t] = lo
    movq    %rdx, (%r8,%rax,8)

    # Increment t
    incq    %rax
    cmpq    %r14, %rax        # compare t with q
    jl      .Louter_loop      # if t < q, continue

.Ldone:
    # Function epilogue
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

.size lower_bound, .-lower_bound
