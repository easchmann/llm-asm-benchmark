    .text
    .globl sort8
    .type sort8, @function
sort8:
    pushq %rbp
    movq %rsp, %rbp
    
    # %rdi = n, %rsi = a
    # Number of groups = n / 8
    movq %rdi, %rcx
    sarq $3, %rcx          # rcx = number of groups
    movq %rsi, %r8         # r8 = base pointer to array
    
    .Louter:
    testq %rcx, %rcx
    je .Lend_outer
    
    decq %rcx
    
    # Process one group of 8 elements starting at r8
    # Load 8 elements
    movq 0(%r8), %rax      # e0
    movq 8(%r8), %rbx      # e1
    movq 16(%r8), %r10     # e2
    movq 24(%r8), %r11     # e3
    movq 32(%r8), %r12     # e4
    movq 40(%r8), %r13     # e5
    movq 48(%r8), %r14     # e6
    movq 56(%r8), %r15     # e7
    
    # Sort these 8 values using comparison-exchange network
    # Compare and swap pairs to sort
    
    # Helper macro-like: cmp_swap(x, y) makes x <= y
    # if x > y: swap
    
    # Round 1: compare (e0,e1), (e2,e3), (e4,e5), (e6,e7)
    cmpq %rbx, %rax
    cmovgq %rbx, %rax      # e0 = min(e0,e1) -- wait, cmovg: if src > dest... no
    # cmovgq %src, %dst: if CF=0 (i.e., >=) then dst=src? No.
    # cmovgq moves if OF=0 and CF=0, i.e., unsigned/signed greater? 
    # For signed: cmovgq is "if greater" (signed)
    # We want: if rax > rbx, swap. So if rax > rbx, rax gets rbx's value and rbx gets rax's old value.
    # Let's do:
    # tmp = rax
    # if rax > rbx: rax = rbx; rbx = tmp
    
    # Let me use a cleaner method with explicit swaps.
    
    # Round 1
    cmpq %rbx, %rax
    jb .L1a_done1
    movq %rax, %r10        # r10 = rax (temp)
    movq %rbx, %rax        # e0 = e1
    movq %r10, %rbx        # e1 = old e0
.L1a_done1:
    
    cmpq %r11, %r10
    jb .L1b_done2
    movq %r10, %rax        # rax = temp for e2
    movq %r11, %r10        # e2 = e3
    movq %rax, %r11        # e3 = old e2
.L1b_done2:
    
    cmpq %r13, %r12
    jb .L1c_done3
    movq %r12, %rax        # temp
    movq %r13, %r12        # e4 = e5
    movq %rax, %r13        # e5 = old e4
.L1c_done3:
    
    cmpq %r15, %r14
    jb .L1d_done4
    movq %r14, %rax        # temp
    movq %r15, %r14        # e6 = e7
    movq %rax, %r15        # e7 = old e6
.L1d_done4:
    
    # Round 2: compare (e0,e2), (e1,e3), (e4,e6), (e5,e7)
    cmpq %r10, %rax
    jb .L2a_done1
    movq %rax, %rbx        # temp
    movq %r10, %rax        # e0 = e2
    movq %rbx, %r10        # e2 = old e0
.L2a_done1:
    
    cmpq %r11, %rbx
    jb .L2b_done2
    movq %rbx, %rax        # temp
    movq %r11, %rbx        # e1 = e3
    movq %rax, %r11        # e3 = old e1
.L2b_done2:
    
    cmpq %r14, %r12
    jb .L2c_done3
    movq %r12, %rax        # temp
    movq %r14, %r12        # e4 = e6
    movq %rax, %r14        # e6 = old e4
.L2c_done3:
    
    cmpq %r15, %r13
    jb .L2d_done4
    movq %r13, %rax        # temp
    movq %r15, %r13        # e5 = e7
    movq %rax, %r15        # e7 = old e5
.L2d_done4:
    
    # Round 3: compare (e0,e4), (e1,e5), (e2,e6), (e3,e7)
    cmpq %r12, %rax
    jb .L3a_done1
    movq %rax, %rbx        # temp
    movq %r12, %rax        # e0 = e4
    movq %rbx, %r12        # e4 = old e0
.L3a_done1:
    
    cmpq %r13, %rbx
    jb .L3b_done2
    movq %rbx, %rax        # temp
    movq %r13, %rbx        # e1 = e5
    movq %rax, %r13        # e5 = old e1
.L3b_done2:
    
    cmpq %r14, %r10
    jb .L3c_done3
    movq %r10, %rax        # temp
    movq %r14, %r10        # e2 = e6
    movq %rax, %r14        # e6 = old e2
.L3c_done3:
    
    cmpq %r15, %r11
    jb .L3d_done4
    movq %r11, %rax        # temp
    movq %r15, %r11        # e3 = e7
    movq %rax, %r15        # e7 = old e3
.L3d_done4:
    
    # Round 4: compare (e1,e4), (e2,e5)
    cmpq %r12, %rbx
    jb .L4a_done1
    movq %rbx, %rax        # temp
    movq %r12, %rbx        # e1 = e4
    movq %rax, %r12        # e4 = old e1
.L4a_done1:
    
    cmpq %r13, %r10
    jb .L4b_done2
    movq %r10, %rax        # temp
    movq %r13, %r10        # e2 = e5
    movq %rax, %r13        # e5 = old e2
.L4b_done2:
    
    # Round 5: compare (e2,e4)
    cmpq %r12, %r10
    jb .L5a_done1
    movq %r10, %rax        # temp
    movq %r12, %r10        # e2 = e4
    movq %rax, %r12        # e4 = old e2
.L5a_done1:
    
    # Store back
    movq %rax, 0(%r8)
    movq %rbx, 8(%r8)
    movq %r10, 16(%r8)
    movq %r11, 24(%r8)
    movq %r12, 32(%r8)
    movq %r13, 40(%r8)
    movq %r14, 48(%r8)
    movq %r15, 56(%r8)
    
    addq $64, %r8          # advance to next group
    jmp .Louter
    
.Lend_outer:
    popq %rbp
    ret

    .size sort8, .-sort8
