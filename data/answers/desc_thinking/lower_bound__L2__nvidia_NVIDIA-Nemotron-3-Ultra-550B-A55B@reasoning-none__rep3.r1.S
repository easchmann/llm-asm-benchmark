#include <immintrin.h>

.section .text
.global lower_bound
.type lower_bound, @function
.align 16

lower_bound:
    # Register assignment (System V AMD64 ABI)
    # rdi = n, rsi = sorted, rdx = q, rcx = keys, r8 = idx
    # r9..r15 are callee-saved if used

    # Prologue: save callee-saved registers we will use
    pushq %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # Move arguments to callee-saved registers for safekeeping
    movq %rdi, %r12       # r12 = n
    movq %rsi, %r13       # r13 = sorted
    movq %rdx, %r14       # r14 = q
    movq %rcx, %r15       # r15 = keys
    movq %r8,  %rbp       # rbp = idx (output)

    testq %r14, %r14
    jz .Ldone_q_zero

    # Main loop over queries
    xorl %esi, %esi       # esi = t = 0 (query index)
    .align 16
.Lquery_loop:
    # Load key for this query
    movq (%r15,%rsi,8), %rdi      # rdi = keys[t]

    # Binary search on sorted[0..n-1] for lower_bound of rdi
    # Result in rax = index in [0, n]
    xorl %eax, %eax       # low = 0
    movq %r12, %rdx       # high = n
    # Binary search loop
    .align 16
.Lbinsearch_loop:
    cmpq %rax, %rdx
    jbe .Lbinsearch_done  # if low >= high, done
    # mid = low + (high - low) / 2
    movq %rdx, %rcx
    subq %rax, %rcx
    shrq $1, %rcx
    addq %rax, %rcx       # rcx = mid
    # Load sorted[mid]
    movq (%r13,%rcx,8), %rbx
    cmpq %rdi, %rbx       # compare key with sorted[mid]
    jl .Lmid_less         # if sorted[mid] < key: low = mid + 1
    # else sorted[mid] >= key: high = mid
    movq %rcx, %rdx
    jmp .Lbinsearch_loop
.Lmid_less:
    # low = mid + 1
    leaq 1(%rcx), %rax
    jmp .Lbinsearch_loop
.Lbinsearch_done:
    # rax = low = high = lower_bound index
    movq %rax, (%rbp,%rsi,8)   # idx[t] = rax

    # Next query
    incq %rsi
    cmpq %r14, %rsi
    jne .Lquery_loop

.Ldone_q_zero:
    # Epilogue: restore callee-saved registers
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret

.size lower_bound, .-lower_bound
