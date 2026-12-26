    .text
    .globl lower_bound
    .type lower_bound, @function
lower_bound:
    # rdi = n, rsi = sorted, rdx = q, rcx = keys, r8 = idx
    # Use only caller-saved registers: rax, rcx, rdx, rsi, rdi, r8, r9, r10, r11
    xor    %eax, %eax            # t = 0
.Louter_loop:
    cmp    %rdx, %rax
    jge    .Ldone

    mov    (%rcx,%rax,8), %r10   # key = keys[t]
    xor    %r9, %r9              # lo = 0
    mov    %rdi, %r11            # hi = n

.Lwhile:
    cmp    %r9, %r11
    jle    .Lendwhile
    mov    %r11, %rcx            # rcx = hi (re-use rcx as temp, keys ptr already fetched)
    sub    %r9, %rcx
    shr    $1, %rcx
    add    %r9, %rcx             # mid = lo + (hi-lo)/2
    # sorted pointer is in rsi; sorted pointer not clobbered.
    # Reload keys pointer? keys pointer was in rcx originally; we clobbered it.
    # So we must keep keys pointer in another register. Reorganize instead.

